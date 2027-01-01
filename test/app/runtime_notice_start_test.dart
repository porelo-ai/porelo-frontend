import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/daemon_life.dart';
import 'package:porelo_frontend/src/app/fleet_model.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/operations.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/app/start_agents.dart';
import 'package:porelo_frontend/src/app/start_run.dart';
import 'package:porelo_frontend/src/app/start_work.dart';

import '../features/support/world.dart' show FakeBackend, World, wire;
import '../support/said.dart';
import '../support/signed_host.dart' show RecordingTunnels;

const _vm = Machine(name: 'vm', kind: 'unix', socketPath: '/run/vm.sock');

const _first = RuntimeNotice(runtime: 'microsandbox', lacks: ['gate'], id: 'microsandbox:gate');
const _changed = RuntimeNotice(runtime: 'microsandbox', lacks: ['gate', 'egress_enforced'], id: 'microsandbox:more');

/// What a person reads once of a weaker runtime: nothing is sent before it, and the start that follows says it was read.
void main() {
  group('the form', () {
    late FakeBackend machine;
    late StartWork starting;

    Future<void> open() async {
      starting = StartWork();
      addTearDown(starting.dispose);
      await starting.open(machine, machine.theProjectsItHas.first);
      if (starting.repository == null && starting.offeredRepositories.isNotEmpty) {
        starting.chooseRepository(starting.offeredRepositories.first);
      }
      starting
        ..chooseMode(Mode.agent)
        ..chooseAgent('an-agent')
        ..callIt('first');
      await pumpEventQueue();
      expect(starting.ready, isTrue, reason: '${starting.repositoryProblem} ${starting.taskProblem}');
    }

    Future<void> press() async {
      await starting.confirm();
      starting.press()!.send().listen((_) {});
      await pumpEventQueue();
    }

    setUp(() => machine = FakeBackend(const <Task>[]));

    // Harm: the machine never learns that it was read and asks for it before every start, or the start hides it.
    test('has the notice, sends its id, and the next form has none', () async {
      machine.runtimeNotice = _first;
      await open();
      expect(starting.runtimeNotice?.id, _first.id);
      await press();
      expect(machine.runtimeNoticesShown, [_first.id]);

      await open();
      expect(starting.runtimeNotice, isNull);
      await press();
      expect(machine.runtimeNoticesShown, [_first.id, null]);
    });

    // Harm: a task starts with less protection than the person was told, for the notice came with the last check.
    test('holds a start whose notice came or changed with the last check, until it is pressed again', () async {
      await open();
      for (final notice in [_first, _changed]) {
        machine.runtimeNotice = notice;
        await expectLater(starting.confirm(), throwsA(isA<StartHeld>()));
        expect(machine.runtimeNoticesShown, isEmpty);
        expect(starting.runtimeNotice?.id, notice.id);
      }
      await press();
      expect(machine.runtimeNoticesShown, [_changed.id]);
    });

    // Harm: what the person read for one machine is said to another, which then never says its own.
    test('keeps no notice of a machine it left', () async {
      machine.runtimeNotice = _first;
      await open();
      starting.leaveTheMachine();
      expect(starting.runtimeNotice, isNull);
    });
  });

  // Harm: several agents start with less protection and nothing says so, or it is said once for each.
  test('the start of several agents says it once, and each start sends it', () async {
    final machine = FakeBackend(const <Task>[])..runtimeNotice = _first;
    final project = Project.from(
      said(contract.Project.fromJson, const <String, dynamic>{
        'name': 'checkout',
        'securityClass': 'guarded',
        'file': '/srv/checkout/project.yml',
        'repositories': <Map<String, dynamic>>[
          <String, dynamic>{'name': 'checkout', 'own': true},
          <String, dynamic>{'name': 'web', 'agent': 'an-agent', 'carriedHere': true},
          <String, dynamic>{'name': 'ledger', 'agent': 'an-agent', 'carriedHere': true},
        ],
      }),
    );
    machine.theProjectsItHas = [project];
    final agents = StartAgents();
    addTearDown(agents.dispose);
    await agents.open(machine, project);
    await pumpEventQueue();
    expect(agents.toStart.where((each) => !each.continues), hasLength(2));
    expect([for (final each in agents.runtimeNotices) each.id], [_first.id]);
    final started = agents.startAll();
    for (var i = 0; i < 2; i++) {
      await pumpEventQueue();
      await machine.launch.close();
    }
    await started;
    expect(machine.runtimeNoticesShown, [_first.id, _first.id]);
  });

  group('a task of the machine', () {
    late FakeBackend backend;
    late Machines machines;
    late FleetModel fleet;
    late Operations operations;

    setUp(() async {
      backend = FakeBackend([
        Task.from(
          said(contract.Task.fromJson, <String, dynamic>{
            ...wire(World.aTask('porelo-checkout-shell', 'checkout', mode: 'UNATTENDED')),
            'running': false,
            'repository': 'payments-api',
          }),
        ),
      ]);
      final settings = Settings(MemorySettingsStore());
      addTearDown(settings.dispose);
      await settings.load();
      machines = Machines(settings, reach: (_) => backend, tunnels: RecordingTunnels());
      addTearDown(machines.dispose);
      await machines.load();
      await machines.add(_vm);
      fleet = machines.watching(_vm)!;
      await fleet.connect();
      operations = Operations();
      addTearDown(operations.dispose);
    });

    Future<void> recreate(Future<bool> Function(RuntimeNotice? notice) answer) =>
        DaemonLife(machines: machines, operations: operations).recreate(
          fleet.tasks.single,
          machine: _vm,
          fleet: fleet,
          confirm: (notice) async => answer(await notice),
          windowHere: () => true,
          openOperation: (_) {},
        );

    StartRun runs() {
      final shell = ShellModel();
      addTearDown(shell.dispose);
      final starting = StartWork();
      addTearDown(starting.dispose);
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
      return run;
    }

    Future<void> again(Future<bool> Function(RuntimeNotice? notice) answer) =>
        runs().again(_vm, fleet.tasks.single, confirm: answer);

    // Harm: the same work runs twice, once for each press while nothing seemed to happen.
    test('pressed twice while the machine is asked it starts once, and can be started again later', () async {
      final run = runs();
      final held = backend.heldReadiness = Completer<void>();
      final presses = [for (var i = 0; i < 2; i++) run.again(_vm, fleet.tasks.single, confirm: (_) async => true)];
      await pumpEventQueue();
      expect(backend.starts, isEmpty);
      expect(fleet.status, 'Asking vm…');
      backend.heldReadiness = null;
      held.complete();
      await Future.wait(presses);
      expect(backend.starts, hasLength(1));
      await run.again(_vm, fleet.tasks.single, confirm: (_) async => true);
      expect(backend.starts, hasLength(2));
    });

    for (final (way, start) in <(String, Future<void> Function(Future<bool> Function(RuntimeNotice?)))>[
      ('recreated', (answer) => recreate(answer)),
      ('started again', (answer) => again(answer)),
    ]) {
      // Harm: the machine is asked for nothing, and the task runs with less protection unsaid.
      test('$way is asked about first, and the yes goes with its start', () async {
        backend.runtimeNotice = _first;
        final read = <String?>[];
        await start((notice) async {
          expect(backend.runtimeNoticesShown, isEmpty);
          read.add(notice?.id);
          return true;
        });
        expect(read, [_first.id]);
        expect(backend.runtimeNoticesShown, [_first.id]);
      });

      // Harm: work is removed or started although the person left, or the notice never comes back.
      test('$way and left at the notice sends nothing, and it stays to be said', () async {
        backend.runtimeNotice = _first;
        await start((_) async => false);
        expect(backend.runtimeNoticesShown, isEmpty);
        expect(backend.removals, isEmpty);
        expect(backend.runtimeNotice, _first);
      });

      // Harm: a machine that cannot answer whether work can start keeps a person from their stopped work.
      test('$way where the check fails goes on, and says nothing was read', () async {
        backend
          ..runtimeNotice = _first
          ..readinessFails = const Disconnected('the tunnel went away');
        await start((notice) async => notice == null);
        expect(backend.runtimeNoticesShown, [null]);
        expect(backend.runtimeNotice, _first);
      });
    }
  });
}
