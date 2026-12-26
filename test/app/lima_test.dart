import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/block_host.dart';
import 'package:porelo_frontend/src/app/connection_trial.dart';
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/installation_run.dart';
import 'package:porelo_frontend/src/app/lima.dart';
import 'package:porelo_frontend/src/app/lima_checks.dart';
import 'package:porelo_frontend/src/app/login_forward.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/run_here.dart';
import 'package:porelo_frontend/src/app/run_porelo.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/tunnel/ssh_command.dart';

import '../features/support/world.dart';
import '../support/lima.dart';

void main() {
  late Desk before;
  late FakeLima mac;
  setUp(() {
    before = desk;
    desk = MacDesk(const {'HOME': '/Users/alice'});
    mac = FakeLima();
  });
  tearDown(() {
    desk = before;
    Machine.thisComputersVm = null;
  });

  Machines machinesOver(SettingsStore store) {
    final machines = Machines(
      Settings(store),
      // Nothing answers on the Mac itself.
      reach: (machine) => machine.isLima
          ? FakeBackend(const <Task>[])
          : (FakeBackend(const <Task>[])..absent = const Disconnected('Nothing answers here.')),
      tunnels: FakeTunnels(),
      lima: mac.lima,
    );
    addTearDown(machines.dispose);
    return machines;
  }

  Future<Map<String, Object?>> onlyStored(MemorySettingsStore store) async =>
      ((await store.read())['machines']! as List<Object?>).single! as Map<String, Object?>;

  group('Lima', () {
    // Harm: a Lima that fails reads as a Mac without a VM, and the person is led to make a second one.
    test('a list that fails, or does not read, is refused and never empty', () async {
      mac.listAnswer = ranWith(1, '', 'level=fatal msg="no such folder"');
      await expectLater(mac.lima.list(), throwsA(isA<LimaRefused>()));
      mac.listAnswer = ranWith(0, 'not json\n', '');
      await expectLater(mac.lima.list(), throwsA(isA<LimaRefused>()));
      mac.listAnswer = ranWith(0, '{"name":"work"}\n', '');
      await expectLater(mac.lima.list(), throwsA(isA<LimaRefused>()));
      await expectLater(Lima(isThere: (_) => false).list(), throwsA(isA<LimaRefused>()));
      mac.listAnswer = ranWith(0, '', '');
      expect(await mac.lima.list(), isEmpty);
    });

    test(
      'of the VMs that run with a Porelo it takes default, else the first listed, and asks no stopped one',
      () async {
        mac.vms = {'a': 'Stopped', 'b': 'Running', 'default': 'Running', 'c': 'Running'};
        mac.withPorelo = {'a', 'b', 'c', 'default'};
        expect((await mac.lima.withPorelo())?.name, 'default');
        mac.withPorelo = {'a', 'b', 'c'};
        expect((await mac.lima.withPorelo())?.name, 'b');
        mac.withPorelo = {'a'};
        expect(await mac.lima.withPorelo(), isNull);
        expect(mac.insideOf('a'), isEmpty, reason: 'limactl shell starts nothing, and a stopped VM is not asked');
      },
    );

    // Harm: default hangs once, the next VM is kept as this computer for good.
    test('one that does not say whether it has a Porelo leaves the choice open', () async {
      mac.vms = {'default': 'Running', 'b': 'Running'};
      mac.withPorelo = {'b'};
      mac.silent = {'default'};
      await expectLater(mac.lima.withPorelo(), throwsA(isA<LimaRefused>()));
    });

    // Harm: another account of the Mac holds the port of a VM and gives its own key, which is then trusted for good.
    test('under a Lima that checks no key, one is taken only while this account listens on the port', () async {
      mac.vms = {'work': 'Running'};
      mac.config = lima221;
      final vm = await mac.lima.running('work');
      expect(await mac.lima.hostKey(vm), FakeLima.key);
      mac.listeners = [''];
      await expectLater(mac.lima.hostKey(vm), throwsA(isA<LimaRefused>()));
      mac.listeners = ['p41\n', 'p42\n'];
      await expectLater(mac.lima.hostKey(vm), throwsA(isA<LimaRefused>()), reason: 'it changed while the key was read');
      mac
        ..config = lima231
        ..listeners = [''];
      expect(await mac.lima.hostKey(vm), FakeLima.key, reason: "Lima's own ssh refuses another key there");
    });
  });

  group('the entry', () {
    late Machine work;
    setUp(() => work = Machine.lima(name: 'build', vm: 'work', hostKey: FakeLima.key));

    test('it keeps the VM and its key alone, and both survive every copy', () {
      expect(work.stored, {'name': 'build', 'kind': 'lima', 'vm': 'work', 'hostKey': FakeLima.key});
      expect(Machine.fromStored(work.stored), work);
      for (final copy in [work.withDisconnected(true), work.withSocketPath('/tmp/other')]) {
        expect((copy.vm, copy.hostKey), ('work', FakeLima.key));
      }
      expect(work, isNot(Machine.lima(name: 'build', vm: 'work', hostKey: FakeLima.otherKey)));
      expect(work, isNot(Machine.lima(name: 'build', vm: 'other', hostKey: FakeLima.key)));
    });

    // Harm: a name in frontend.json reaches limactl or ssh as an option, or a VM is reached without its key.
    test('one without a VM or a key it can be held to is not reached', () {
      expect(work.whyNotReachableHere, isNull);
      for (final (vm, key) in [('-x', FakeLima.key), ('', FakeLima.key), ('work', ''), ('work', 'ssh-rsa AAAA')]) {
        expect(
          Machine.lima(name: 'build', vm: vm, hostKey: key).whyNotReachableHere,
          isNotNull,
          reason: '$vm $key',
        );
      }
      desk = before;
      expect(work.whyNotReachableHere, isNotNull, reason: 'only on a Mac');
    });

    // Harm: with the kept connection gone, ssh connects by itself, past the key check and to whatever holds the port.
    test('every other ssh goes over the kept connection or fails', () {
      final options = work.loginSshOptions;
      expect(options, containsAllInOrder(['-F', '/dev/null']));
      expect(
        options,
        containsAll(['ControlPath="${work.controlSocket}"', 'ControlMaster=no', 'ProxyCommand=/usr/bin/false']),
      );
      expect(work.controlSocket, startsWith('/Users/alice/'));
    });

    test('an action of its installation runs there as root without a password of this window', () {
      final way = EntryWay.to(work)!;
      expect(way.asksPassword, isFalse);
      expect(way.follow('run-1')!.first, endsWith('ssh'));
    });
  });

  // Harm: an option of Lima's own file wins over the window's, and another program on the Mac is taken for the VM, or
  // Lima's shared connection is ended with the window.
  for (final (version, config) in [('2.2.1', lima221), ('2.3.1', lima231)]) {
    test('over the ssh.config of Lima $version the window keeps its own trust and its own connection', () async {
      final where = Directory.systemTemp.createTempSync('lima-g-');
      addTearDown(() => where.deleteSync(recursive: true));
      final file = File('${where.path}/ssh.config')..writeAsStringSync(config);
      final machine = Machine.lima(name: 'build', vm: 'work', hostKey: FakeLima.key);
      final command = limaCommand(machine, file.path);
      final asked = Process.runSync('ssh', ['-G', ...command.skip(1)]);
      expect(asked.exitCode, 0, reason: '${asked.stderr}');
      final said = {
        for (final line in const LineSplitter().convert('${asked.stdout}'))
          line.split(' ').first: line.split(' ').skip(1).join(' '),
      };
      expect(said['stricthostkeychecking'], anyOf('true', 'yes'));
      expect(said['nohostauthenticationforlocalhost'], 'no');
      expect(said['userknownhostsfile'], machine.limaKnownHosts);
      expect(said['globalknownhostsfile'], '/dev/null');
      expect(said['hostkeyalias'], 'porelo-lima-work');
      expect(said['hostkeyalgorithms'], 'ssh-ed25519');
      expect(said['updatehostkeys'], anyOf('false', 'no'));
      expect(said['forwardagent'], 'no');
      expect(said['controlpath'], machine.controlSocket);
      expect(said['controlpersist'], 'no');
      expect(said['port'], '52700', reason: "the port is Lima's");
    });
  }

  group('this computer', () {
    test('the VM found is listed first, kept, and has the place of a Mac without a Porelo', () async {
      mac.vms = {'work': 'Running', 'default': 'Running'};
      mac.withPorelo = {'work', 'default'};
      final store = MemorySettingsStore();
      final machines = machinesOver(store);
      await machines.load();
      expect(machines.all.map((each) => each.vm), ['default']);
      expect(machines.all.single.isHere, isTrue);
      expect(machines.poreloIsInstalledHere, isTrue);
      expect((await onlyStored(store))['vm'], 'default');
    });

    // Harm: after a restart of the app another VM is this computer, with another vault and other work.
    test('it stays the same VM over a restart, stopped, gone or not to be asked', () async {
      mac.vms = {'work': 'Running', 'other': 'Running'};
      mac.withPorelo = {'work', 'other'};
      final store = MemorySettingsStore();
      await machinesOver(store).load();
      expect(Machine.thisComputersVm?.vm, 'work');
      for (final now in [
        {'work': 'Stopped', 'other': 'Running'},
        {'other': 'Running', 'default': 'Running'},
        null,
      ]) {
        mac
          ..withPorelo = {'other', 'default'}
          ..vms = now ?? {}
          ..listAnswer = now == null ? ranWith(1, '', 'broken') : null;
        final again = machinesOver(store);
        await again.load();
        await again.lookForThisComputer();
        expect(again.all.map((each) => each.vm), ['work'], reason: '$now');
        expect(again.all.single.isAlwaysListed, isTrue);
      }
    });

    test('a Mac whose VMs have no Porelo lists none of them and says it has none', () async {
      mac.vms = {'work': 'Running'};
      final machines = machinesOver(MemorySettingsStore());
      await machines.load();
      expect(machines.all.where((each) => each.isLima), isEmpty);
      expect(machines.poreloIsInstalledHere, isFalse);
      expect(machines.lacksPorelo(machines.all.single), isTrue);
      // The first added by hand is this computer then.
      await machines.add(Machine.lima(name: 'build', vm: 'work', hostKey: FakeLima.key));
      expect(machines.all.single.isHere, isTrue);
      await machines.add(Machine.lima(name: 'again', vm: 'work', hostKey: FakeLima.key));
      expect(machines.all, hasLength(1), reason: 'a VM is one machine');
    });

    // Harm: an organization's command runs in another VM than this computer's, or a missing connection is taken for a
    // refusal of Porelo's.
    test("Porelo's command line runs in it over the kept connection, or is not started", () async {
      final ran = <List<String>>[];
      final run = poreloRunner(
        run: (program, arguments, {inDirectory, environment = const {}, input, encoding = utf8}) async {
          ran.add([program, ...arguments]);
          return ranWith(0, '', '');
        },
      );
      await expectLater(run('porelo', const ['x']), throwsA(isA<PoreloNotStarted>()));
      final machine = Machine.thisComputersVm = Machine.lima(name: 'build', vm: 'work', hostKey: FakeLima.key);
      await expectLater(run('porelo', const ['x']), throwsA(isA<PoreloNotStarted>()));
      expect(ran, isEmpty);
      final master = cardMaster;
      addTearDown(() => cardMaster = master);
      cardMaster = (control) => control == machine.controlSocket ? 7 : null;
      await run('porelo', const ['x']);
      expect(ran.single, containsAll([...machine.loginSshOptions, 'lima-work']));
      expect(thisComputersMachine(), machine);
    });
  });

  group('another host key', () {
    late MemorySettingsStore store;
    late Machines machines;
    setUp(() async {
      mac.vms = {'work': 'Running'};
      mac.withPorelo = {'work'};
      store = MemorySettingsStore();
      machines = machinesOver(store);
      await machines.load();
      mac.answersWith = FakeLima.otherKey;
    });

    Future<Object?> storedKey() async => (await onlyStored(store))['hostKey'];

    test('the key looked at is kept and connected with', () async {
      final seen = await machines.lookAtItsKey(machines.all.single);
      expect(await storedKey(), FakeLima.key, reason: 'looking takes nothing');
      await machines.takeItsKey(seen);
      expect(machines.all.single.hostKey, FakeLima.otherKey);
      expect(Machine.thisComputersVm, machines.all.single);
      expect(await storedKey(), FakeLima.otherKey);
    });

    // Harm: the person agrees to one key and another is kept.
    test('one that changed since it was looked at is not taken', () async {
      final seen = await machines.lookAtItsKey(machines.all.single);
      mac.answersWith = FakeLima.key;
      await expectLater(machines.takeItsKey(seen), throwsA(isA<WorkspaceRefused>()));
      expect(await storedKey(), FakeLima.key);
    });

    // Harm: a late yes writes a key into an entry that was changed or taken off meanwhile.
    test('one for an entry changed meanwhile is dropped, before and while it is read again', () async {
      final old = machines.all.single;
      final seen = await machines.lookAtItsKey(old);
      await machines.takeItsKey(seen);
      await expectLater(machines.takeItsKey(seen), throwsA(isA<WorkspaceRefused>()));
      expect(machines.all.single.hostKey, FakeLima.otherKey);
    });

    // Harm: a key that could not be saved counts until the window closes, and the old one is back after it.
    test('a save that fails leaves the old key', () async {
      final failing = _Failing(await store.read());
      final again = machinesOver(failing);
      await again.load();
      final seen = await again.lookAtItsKey(again.all.single);
      failing.fails = true;
      await expectLater(again.takeItsKey(seen), throwsA(isA<FileSystemException>()));
      expect(again.all.single.hostKey, FakeLima.key);
      expect(Machine.thisComputersVm?.hostKey, FakeLima.key);
    });
  });

  group('the checks before one is watched', () {
    LimaChecks checks({Future<Trial> Function(Machine)? trying}) {
      final made = LimaChecks(
        lima: mac.lima,
        trying: trying ?? (_) async => const Trial(reached: true, words: 'Reached.'),
      );
      addTearDown(made.dispose);
      return made;
    }

    test('all pass one by one, and the VM is ready with its key', () async {
      mac.vms = {'work': 'Running'};
      mac.withPorelo = {'work'};
      final made = checks()..choose('work');
      await made.check();
      expect(made.findings.map((each) => (each.check, each.passed)), [
        for (final each in LimaCheck.values) (each, true),
      ]);
      expect(made.ready, (vm: 'work', hostKey: FakeLima.key));
    });

    test('a stopped VM ends them, and nothing is asked of it', () async {
      mac.vms = {'lab': 'Stopped'};
      final made = checks()..choose('lab');
      await made.check();
      expect(made.findings.last, isA<LimaFinding>().having((each) => each.check, 'check', LimaCheck.runs));
      expect(made.ready, isNull);
      expect(made.lacksPorelo, isFalse);
      expect(mac.insideOf('lab'), isEmpty);
    });

    test('a VM without a Porelo, or one that does not answer, is where one can be set up', () async {
      mac.vms = {'work': 'Running'};
      final made = checks(trying: (_) async => const Trial(reached: false, words: 'Nothing answers.'))..choose('work');
      await made.check();
      expect((made.findings.last.check, made.lacksPorelo), (LimaCheck.porelo, true));
      mac.withPorelo = {'work'};
      await made.check();
      expect((made.findings.last.check, made.lacksPorelo, made.ready), (LimaCheck.daemon, true, null));
    });

    // Harm: the checks of one VM make another one ready to watch.
    test('what comes in after another VM was chosen is dropped', () async {
      mac.vms = {'work': 'Running', 'other': 'Running'};
      mac.withPorelo = {'work'};
      final trial = Completer<Trial>();
      final made = checks(trying: (_) => trial.future)..choose('work');
      final going = made.check();
      await pumpEventQueue();
      made.choose('other');
      trial.complete(const Trial(reached: true, words: 'Reached.'));
      await going;
      expect(made.findings, isEmpty);
      expect((made.chosen, made.ready, made.busy), ('other', null, false));
    });
  });

  test('the VM is this computer, and neither its commands nor its ports are the own ones of the Mac', () {
    final machine = Machine.thisComputersVm = Machine.lima(name: 'build', vm: 'work', hostKey: FakeLima.key);
    expect(WindowBlockHost.isHere(machine), isTrue);
    expect(machine.isThisComputer, isFalse);
    expect(machine.sharesPortsHere, isFalse);
  });
}

class _Failing extends MemorySettingsStore {
  _Failing(super.stored);

  bool fails = false;

  @override
  Future<void> write(Map<String, Object?> values) async {
    if (fails) throw const FileSystemException('No space left');
    await super.write(values);
  }
}
