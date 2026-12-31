import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/common.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/operations.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/app/start_agents.dart';
import 'package:porelo_frontend/src/app/start_run.dart';
import 'package:porelo_frontend/src/app/start_work.dart';

import '../features/support/world.dart' show FakeBackend;
import '../support/capabilities.dart';
import '../support/said.dart';
import '../support/signed_host.dart' show RecordingTunnels;

const _folder = '/srv/exchange';

FakeBackend _machine() =>
    FakeBackend(const <Task>[])..offersOnly({...offersEverything.functions, StartWork.hostFolderFunction});

/// The folder of the machine a start gives its task, and the acceptance of its reminder.
void main() {
  late FakeBackend machine;
  late StartWork starting;

  Future<void> fill() async {
    if (starting.repository == null && starting.offeredRepositories.isNotEmpty) {
      starting.chooseRepository(starting.offeredRepositories.first);
    }
    starting
      ..chooseMode(Mode.agent)
      ..chooseAgent('an-agent')
      ..callIt('exchange');
    await pumpEventQueue();
    expect(starting.ready, isTrue, reason: '${starting.repositoryProblem} ${starting.taskProblem}');
  }

  setUp(() async {
    machine = _machine();
    starting = StartWork();
    addTearDown(starting.dispose);
    await starting.open(machine, machine.theProjectsItHas.first);
    await fill();
  });

  /// Sends what the press gave, as the window does, and answers the error it ended with.
  Future<Object?> sent(StartPress? pressed) async {
    Object? failed;
    pressed?.send().listen((_) {}, onError: (Object error) => failed = error);
    await pumpEventQueue();
    return failed;
  }

  // Harm: a task is given a folder of another machine that only has the same path.
  test('another machine drops the folder, another project keeps it', () async {
    starting.giveHostFolder(_folder);
    starting.moveTo(machine.theProjectsItHas.last);
    expect(starting.hostFolder, _folder);

    starting.leaveTheMachine();
    expect(starting.hostFolder, isNull);
    final other = _machine();
    await starting.openOrGoOn(other, other.theProjectsItHas.first);
    expect(starting.hostFolder, isNull);

    starting.giveHostFolder(_folder);
    starting.leaveTheMachine();
    await starting.openOrGoOn(machine, machine.theProjectsItHas.first);
    expect(starting.hostFolder, isNull, reason: 'nor is it back on the machine it was chosen on');
  });

  // Harm: the machine was replaced under its name while the form stood open, and gets a path of the one before.
  test('a machine connected anew under its name does not get the folder of the one before', () async {
    starting.giveHostFolder(_folder);
    final anew = _machine();
    starting.leaveTheMachine();
    await starting.openOrGoOn(anew, anew.theProjectsItHas.first);
    starting.giveHostFolder(_folder);
    await starting.openOrGoOn(machine, machine.theProjectsItHas.first);
    expect(starting.hostFolder, isNull);
  });

  // Harm: a start that failed is sent once more without the reminder.
  test('a form opened again has the folder and not the acceptance', () async {
    starting
      ..giveHostFolder(_folder)
      ..acceptTheRisk();
    final pressed = starting.press()!;
    final project = machine.theProjectsItHas.first;
    starting.close();
    expect(starting.hostFolder, isNull);

    await starting.openAgain(machine, project, pressed.choices, null);
    await pumpEventQueue();
    expect(starting.hostFolder, _folder);
    expect(starting.press(), isNull);
    expect(machine.startedHostFolders, isEmpty);

    final replaced = _machine();
    starting.close();
    await starting.openAgain(replaced, project, pressed.choices, null);
    expect(starting.hostFolder, isNull, reason: 'it was chosen on the machine before');
  });

  // Harm: a task gets a person's folder without the reminder.
  test('without the acceptance nothing is sent, on either way into the start', () async {
    starting.giveHostFolder(_folder);
    expect(starting.press(), isNull);
    expect(await starting.begin(machine).isEmpty, isTrue);
    expect(machine.startedHostFolders, isEmpty);
  });

  // Harm: one yes starts task after task with the person's folder.
  test('one acceptance is one start: a second press, a second send and begin leave without it', () async {
    starting
      ..giveHostFolder(_folder)
      ..acceptTheRisk();
    final pressed = starting.press();
    expect(pressed, isNotNull);
    expect(starting.press(), isNull);
    expect(await starting.begin(machine).isEmpty, isTrue);

    expect(await sent(pressed), isNull);
    expect(machine.startedHostFolders, [(folder: _folder, accepted: true)]);
    expect(await sent(pressed), isA<StartHeld>());
    expect(machine.startedHostFolders, hasLength(1));

    starting.acceptTheRisk();
    starting.begin(machine).listen((_) {});
    await pumpEventQueue();
    expect(machine.startedHostFolders, hasLength(2));
    expect(await starting.begin(machine).isEmpty, isTrue);
    expect(machine.startedHostFolders, hasLength(2));
  });

  // Harm: a press that started nothing leaves its yes behind, and a later one starts on it unseen.
  test('a press that is held uses the acceptance up', () async {
    starting
      ..giveHostFolder(_folder)
      ..acceptTheRisk();
    machine.whileAskedToStart = () async => throw const Disconnected('the tunnel went away');
    await expectLater(starting.confirm(), throwsA(anything));
    machine.whileAskedToStart = null;
    await starting.confirm();
    expect(starting.ready, isTrue);
    expect(starting.press(), isNull, reason: 'the confirm before it threw');

    starting
      ..acceptTheRisk()
      ..callIt('Not A Name!');
    expect(starting.press(), isNull);
    starting.callIt('exchange');
    await pumpEventQueue();
    expect(starting.ready, isTrue);
    expect(starting.press(), isNull, reason: 'the press before it was not ready');
    expect(machine.startedHostFolders, isEmpty);
  });

  // Harm: a yes to one folder gives the task another one.
  test('another folder, and the same one chosen anew, ask for the acceptance again', () async {
    for (final next in ['/srv/other', _folder]) {
      starting
        ..giveHostFolder(_folder)
        ..acceptTheRisk()
        ..giveHostFolder(next);
      expect(starting.press(), isNull);
    }
    expect(machine.startedHostFolders, isEmpty);
  });

  // Harm: the machine behind the connection was exchanged, and the yes meant the one before.
  test('a machine that offers other functions than the form was opened on is sent no folder', () async {
    starting
      ..giveHostFolder(_folder)
      ..acceptTheRisk();
    machine.offersOnly({...offersEverything.functions, StartWork.hostFolderFunction}..remove('Vault'));
    expect(starting.press(), isNull);
    expect(machine.startedHostFolders, isEmpty);
  });

  // Harm: a path that ends in a space leads to another folder.
  test('the path is sent exactly as the machine said it', () async {
    starting
      ..giveHostFolder('$_folder ')
      ..acceptTheRisk();
    await sent(starting.press());
    expect(machine.startedHostFolders.single.folder, '$_folder ');
  });

  test('a start without a folder is sent as ever, as often as it is pressed, and says none', () async {
    await sent(starting.press());
    await sent(starting.press());
    starting
      ..giveHostFolder(_folder)
      ..acceptTheRisk()
      ..giveHostFolder(null);
    await sent(starting.press());
    expect(machine.startedHostFolders, List.filled(3, (folder: null, accepted: false)));
  });

  // Harm: a folder given to one task goes to every agent of the project started after it.
  test('the start of the several agents sends none, also after a start with a folder', () async {
    starting
      ..giveHostFolder(_folder)
      ..acceptTheRisk();
    await sent(starting.press());
    machine.startedHostFolders.clear();

    final agents = StartAgents();
    addTearDown(agents.dispose);
    final project = Project.from(
      said(contract.Project.fromJson, const <String, dynamic>{
        'name': 'checkout',
        'securityClass': 'guarded',
        'file': '/srv/checkout/project.yml',
        'repositories': <Map<String, dynamic>>[
          <String, dynamic>{'name': 'checkout', 'own': true},
          <String, dynamic>{'name': 'ledger', 'agent': 'an-agent', 'carriedHere': true},
        ],
      }),
    );
    machine.theProjectsItHas = [project];
    await agents.open(machine, project);
    await pumpEventQueue();
    expect(agents.toStart, isNotEmpty);
    // The stand-in's start goes on until it is ended.
    unawaited(agents.startAll());
    await pumpEventQueue();
    expect(machine.startedHostFolders, isNotEmpty);
    expect(machine.startedHostFolders.toSet(), {(folder: null, accepted: false)});
  });

  // Harm: a review reads and changes a folder that was chosen for work.
  test('a review sends none, and is not held for the reminder', () async {
    starting.giveHostFolder(_folder);
    starting.takeInDefault(
      Project.named(defaultProject),
      'shop',
      checkout: const CheckoutHere(branch: 'fix', origin: '', path: '/home/me/shop'),
    );
    starting.review(
      const OpenPullRequest(12, url: 'https://git.example.org/a/shop/pulls/12', title: 'Fix it', target: 'main'),
      of: starting.checkout,
    );
    await pumpEventQueue();
    expect(starting.reviewing, isNotNull);
    expect(starting.givesHostFolder, isFalse);
    await sent(starting.press());
    expect(machine.reviewsStarted, hasLength(1));
    expect(machine.startedHostFolders, isEmpty);
  });

  // Harm: the person's yes for one machine goes to what took its place while the machine was asked.
  test('a machine replaced or forgotten after the press on the form is sent nothing', () async {
    const vm = Machine(name: 'vm', kind: 'unix', socketPath: '/run/vm.sock');
    for (final replaced in [true, false]) {
      final opened = <FakeBackend>[];
      final settings = Settings(MemorySettingsStore());
      addTearDown(settings.dispose);
      await settings.load();
      final machines = Machines(
        settings,
        reach: (_) {
          opened.add(_machine());
          return opened.last;
        },
        tunnels: RecordingTunnels(),
      );
      addTearDown(machines.dispose);
      await machines.load();
      await machines.add(vm);
      await machines.watching(vm)!.connect();
      final operations = Operations();
      addTearDown(operations.dispose);
      final shell = ShellModel();
      addTearDown(shell.dispose);
      final run = StartRun(
        machines: machines,
        operations: operations,
        starting: starting,
        shell: shell,
        signInOn: (signIn, _) => signIn,
        notWatchedYet: (_) {},
        refusedLate: (_) {},
        changed: () {},
        open: () => true,
      );
      addTearDown(run.dispose);
      machine = machines.watching(vm)!.backend as FakeBackend;
      starting.close();
      await starting.open(machine, machine.theProjectsItHas.first);
      await fill();
      starting
        ..giveHostFolder(_folder)
        ..acceptTheRisk();
      if (replaced) {
        await machines.disconnect(vm);
        await machines.reconnect(machines.all.firstWhere((each) => each.name == 'vm'));
      } else {
        await machines.forget(vm);
      }
      await pumpEventQueue();
      final now = machines.all.where((each) => each.name == 'vm').firstOrNull;
      expect(now != null, replaced);
      expect(run.begin(now ?? vm), isFalse);
      expect([for (final each in opened) ...each.startedHostFolders], isEmpty);
    }
  });
}
