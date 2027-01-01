import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/block_host.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/run_here.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/app/task_certifying.dart';
import 'package:porelo_frontend/src/wire/limit_factors.dart';

import '../features/support/world.dart';
import '../support/said.dart';

Task _task(String name, {bool certified = true, DateTime? until}) => Task.from(
  said(contract.Task.fromJson, <String, dynamic>{
    'name': 'porelo-acme-$name',
    'task': name,
    'project': 'acme',
    'running': false,
    'certified': certified,
    'certifiedUntil': until?.toIso8601String() ?? '',
  }),
);

void main() {
  const there = Machine(name: 'there', socketPath: '/nowhere/there.sock');
  final ended = DateTime.now().toUtc().subtract(const Duration(hours: 1));
  final day = DateTime.now().toUtc().add(const Duration(days: 2));
  final until = DateTime.utc(day.year, day.month, day.day, 5, 6, 7, 890);
  final before = machineSettings.of(null);
  late FakeBackend here;
  late Machines machines;
  late WindowBlockHost host;
  late List<List<String>> asked;
  late Future<Ran> Function() answer;

  setUp(() async {
    machineSettings.keep(
      machineLimits.local ?? '',
      const AccountSettings(certificateDays: 7, cardDays: 365, renewNoticeDays: 14, askedAboutDays: 30, keptDays: 30),
    );
    final tasks = [
      _task('ended', until: ended),
      _task('holds', until: DateTime.now().toUtc().add(const Duration(hours: 1))),
      _task('unsaid'),
      _task('none', certified: false),
    ];
    here = FakeBackend(tasks);
    final settings = Settings(MemorySettingsStore());
    machines = Machines(
      settings,
      reach: (machine) => machine.name == there.name ? FakeBackend(tasks) : here,
      tunnels: FakeTunnels(),
    );
    await machines.load();
    await machines.add(there);
    host = WindowBlockHost('b', machines: machines, shell: ShellModel(), settings: settings);
    asked = [];
    answer = () async => (code: 0, out: '', err: '');
    final runner = certifyAgainRunner;
    certifyAgainRunner = (program, arguments, {inDirectory, environment = const <String, String>{}, input}) {
      asked.add([program, ...arguments]);
      return answer();
    };
    addTearDown(() => certifyAgainRunner = runner);
    addTearDown(machines.dispose);
    addTearDown(host.dispose);
    for (final each in machines.all) {
      await machines.of(each).untilAsked();
    }
  });

  tearDown(() {
    if (before != null) machineSettings.keep(machineLimits.local ?? '', before);
  });

  Future<void> certify(String name, {String? machine, DateTime? end}) => host.certifyTask(
    BlockTask(machine: machine ?? machines.all.first.name, project: 'acme', name: 'porelo-acme-$name'),
    end ?? until,
  );

  Matcher refused(String name, String words, {bool notOffered = false}) => throwsA(
    isA<BlockRefusal>()
        .having((each) => each.name, 'name', name)
        .having((each) => each.words, 'words', contains(words))
        .having((each) => each.notOffered, 'notOffered', notOffered),
  );

  // Harm: work goes on in a task whose certificate ended, and its push is refused once it is done.
  test('a task whose certificate ended is certified until the end asked for, and its machine is read again', () async {
    final listed = here.projectsListed;

    await certify('ended');

    expect(asked, [
      [
        'porelo', 'task', 'certify', 'ended', '--project', 'acme', //
        '--until', '${day.toIso8601String().substring(0, 10)}T05:06:07Z', // not-a-citation
      ],
    ]);
    expect(here.projectsListed, greaterThan(listed));
  });

  // Harm: one that may have ended is told as holding, as no end was said.
  test('a certificate whose end the machine does not say is certified anew', () async {
    await certify('unsaid');

    expect(asked.single, contains('unsaid'));
  });

  // Harm: the person is asked for their key at every rework, and a released end is moved without a need.
  test('a certificate that holds, and a task without one, are left as they are, on any machine', () async {
    await certify('holds');
    await certify('none');
    await certify('holds', machine: there.name);

    expect(asked, isEmpty);
  });

  // Harm: this computer's agent certifies a task of the same name here in place of the one on the other machine.
  test('a task on another machine is not offered, and nobody is asked', () async {
    await expectLater(certify('ended', machine: there.name), refused('NotOffered', 'there', notOffered: true));

    expect(asked, isEmpty);
  });

  // Harm: a certificate outlives the account's days, or ends earlier than the person was shown.
  test('an end later than a release may have, or past, is refused before anyone is asked', () async {
    final latest = host.latestReleaseEnd()!;
    await expectLater(certify('ended', end: latest.add(const Duration(minutes: 1))), refused('TooLong', '7 days'));
    await expectLater(certify('ended', end: ended), refused('NotCertified', 'has passed'));
    await expectLater(certify('gone'), refused('NoTask', 'does not know'));

    expect(asked, isEmpty);
  });

  // Harm: the person gets two asks for one signature, and may sign for the wrong one.
  test('two calls are certified one after the other', () async {
    final first = Completer<Ran>();
    answer = () => first.future;
    final calls = Future.wait([certify('ended'), certify('unsaid')]);
    await pumpEventQueue();
    expect(asked, hasLength(1));

    first.complete((code: 0, out: '', err: ''));
    await calls;
    expect([for (final each in asked) each[3]], ['ended', 'unsaid']);
  });

  // Harm: the person is asked to sign for a window that is gone.
  test('a call still waiting when the window goes certifies nothing', () async {
    final leaving = WindowBlockHost(
      'c',
      machines: machines,
      shell: ShellModel(),
      settings: Settings(MemorySettingsStore()),
    );
    final call = leaving.certifyTask(
      BlockTask(machine: machines.all.first.name, project: 'acme', name: 'porelo-acme-ended'),
      until,
    );
    leaving.dispose();

    await expectLater(call, refused('NotConnected', 'window was closed'));
    expect(asked, isEmpty);
  });

  // Harm: the page sends its order although the task cannot push, or the person never learns why not.
  test('a task not certified is refused with the words Porelo said, and its machine is read again', () async {
    answer = () async => (code: 65, out: '', err: 'porelo: the signing key was not unlocked\u001b[2J\n');
    final listed = here.projectsListed;

    await expectLater(
      certify('ended'),
      refused('NotCertified', 'was not certified: the signing key was not unlocked?'),
    );
    expect(here.projectsListed, greaterThan(listed));

    answer = () async => (code: 70, out: '', err: '');
    await expectLater(certify('ended'), refused('NotCertified', 'porelo ended with 70'));
  });
}
