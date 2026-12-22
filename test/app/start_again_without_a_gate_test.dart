import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/daemon_life.dart';
import 'package:porelo_frontend/src/app/fleet_model.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/operations.dart';
import 'package:porelo_frontend/src/app/session.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/app/start_run.dart';
import 'package:porelo_frontend/src/app/start_work.dart';

import '../features/support/world.dart' show FakeBackend, World, wire;
import '../support/said.dart';
import '../support/signed_host.dart' show RecordingTunnels;

/// A task made without a gate, in an empty folder, is started again as it was made; every other one as it stands.
void main() {
  const vm = Machine(name: 'vm', kind: 'unix', socketPath: '/run/vm.sock');

  /// A stopped task of the project checkout, which has two repositories, whose machine recorded [workspace] for it.
  Task task(String? workspace) => Task.from(
    said(contract.Task.fromJson, <String, dynamic>{
      ...wire(World.aTask('porelo-checkout-shell', 'checkout', mode: 'UNATTENDED'))..remove('workspace'),
      'running': false,
      'repository': 'payments-api',
      'workspace': ?workspace,
    }),
  );

  Future<({FakeBackend backend, Machines machines, FleetModel fleet, Operations operations, Task task})> on(
    String? workspace, {
    Set<String>? only,
  }) async {
    final backend = FakeBackend([task(workspace)]);
    if (only != null) backend.offersOnly(only);
    final settings = Settings(MemorySettingsStore());
    addTearDown(settings.dispose);
    await settings.load();
    final machines = Machines(settings, reach: (_) => backend, tunnels: RecordingTunnels());
    addTearDown(machines.dispose);
    await machines.load();
    await machines.add(vm);
    final fleet = machines.watching(vm)!;
    await fleet.connect();
    final operations = Operations();
    addTearDown(operations.dispose);
    return (backend: backend, machines: machines, fleet: fleet, operations: operations, task: fleet.tasks.single);
  }

  /// Recreates its one task, saying yes to whatever is asked; answers whether anything was.
  Future<bool> recreate(
    ({FakeBackend backend, Machines machines, FleetModel fleet, Operations operations, Task task}) it,
  ) async {
    var asked = false;
    await DaemonLife(machines: it.machines, operations: it.operations).recreate(
      it.task,
      machine: vm,
      fleet: it.fleet,
      confirm: () async => asked = true,
      windowHere: () => true,
      openOperation: (_) {},
    );
    return asked;
  }

  // Harm: the task is removed, and the start that follows is refused for its missing gate: the work is gone.
  test('recreating a task made without a gate makes it without one again, on every machine', () async {
    for (final only in <Set<String>?>[null, <String>{}]) {
      final it = await on('none', only: only);
      expect(await recreate(it), isTrue);
      expect(it.backend.removals, hasLength(1));
      expect(it.backend.starts.single.repository, isNull);
      expect(it.backend.startedNoGate, [true]);
    }
  });

  // Harm: work is taken away that its machine then cannot make again.
  test('a task not known to be made without a gate is not removed where the machine offers none', () async {
    for (final workspace in ['own', 'foreign', 'a-word-of-later', null]) {
      final it = await on(workspace, only: {});
      expect(await recreate(it), isFalse, reason: 'nothing to agree to');
      expect(it.backend.removals, isEmpty);
      expect(it.backend.stops, isEmpty);
      expect(it.backend.starts, isEmpty);
      expect(it.fleet.status, contains('was not removed'));
      expect(it.fleet.status, contains('vm offers no gate'));
    }
  });

  // Harm: work with a gate is made again without one, and what it does is never committed.
  test('any other task is recreated in its repository, with its gate', () async {
    for (final workspace in ['own', null]) {
      final it = await on(workspace);
      await recreate(it);
      expect(it.backend.starts.single.repository, 'payments-api');
      expect(it.backend.startedNoGate, [false]);
    }
  });

  // Harm: a task that only reads is refused for a missing gate it never had, or for noGate, which is another kind.
  test('one that only reads is started again as that kind, with a gate at the machine or without', () async {
    for (final (workspace, reading, repository, only) in [
      for (final only in [
        {'Projects'},
        {'Projects', 'Gate'},
      ]) ...[
        ('readOnly', (readOnly: true, allRepositories: false), 'payments-api', only),
        ('allRepositories', (readOnly: false, allRepositories: true), null, only),
      ],
    ]) {
      final pressed = await on(workspace, only: only);
      await pressed.fleet.startAgain(pressed.task);
      expect(pressed.backend.startedAgain.single.repository, repository);
      expect((pressed.backend.startedReading.single, pressed.backend.startedNoGate.single), (reading, false));

      final made = await on(workspace, only: only);
      expect(await recreate(made), isTrue);
      expect(made.backend.starts.single.repository, repository);
      expect((made.backend.startedReading.single, made.backend.startedNoGate.single), (reading, false));

      // What reads the project's repositories needs the projects too: without them nothing is taken away.
      final less = await on(workspace, only: only.difference({'Projects'}));
      expect(await recreate(less), isFalse);
      expect(less.backend.removals, isEmpty);
    }
  });

  // Harm: a person presses start again and the machine refuses its own task.
  test('starting it again carries it the same way, attended or not', () async {
    for (final (workspace, noGate) in [('none', true), ('own', false), (null, false)]) {
      final it = await on(workspace);
      await it.fleet.startAgain(it.task);
      expect(it.backend.startedAgain.single.repository, noGate ? isNull : 'payments-api');
      expect(it.backend.startedNoGate, [noGate]);

      final unattended = await on(workspace);
      final shell = ShellModel();
      addTearDown(shell.dispose);
      final starting = StartWork();
      addTearDown(starting.dispose);
      final sessions = Sessions();
      addTearDown(sessions.dispose);
      StartRun(
        machines: unattended.machines,
        operations: unattended.operations,
        starting: starting,
        shell: shell,
        sessions: sessions,
        signInOn: (signIn, _) => signIn,
        notWatchedYet: (_) {},
        showNewTerminal: (_, _) {},
        openSession: (_, _) {},
        refusedLate: (_) {},
        changed: () {},
        open: () => true,
      ).again(vm, unattended.task);
      expect(unattended.backend.starts.single.repository, noGate ? isNull : 'payments-api');
      expect(unattended.backend.startedNoGate, [noGate]);
    }
  });
}
