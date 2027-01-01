import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/daemon_life.dart';
import 'package:porelo_frontend/src/app/fleet_model.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/operations.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/app/start_run.dart';
import 'package:porelo_frontend/src/app/start_work.dart';

import '../features/support/world.dart' show FakeBackend, World, wire;
import '../support/said.dart';
import '../support/signed_host.dart' show RecordingTunnels;

/// A machine on which something happens while a task is stopped, or once it is removed.
class _Changing extends FakeBackend {
  _Changing(super.tasks);

  Future<void> Function()? whileStopping;
  Future<void> Function()? onceRemoved;

  /// Whether what it answers of its tasks cannot be read any more.
  bool unreadable = false;

  @override
  Future<List<Task>> tasks() async =>
      unreadable ? throw const UnreadableAnswer('its tasks could not be read') : await super.tasks();

  @override
  Future<Stopped> stopTask(String task) async {
    final stopped = await super.stopTask(task);
    await whileStopping?.call();
    return stopped;
  }

  @override
  Future<Removed> removeTask(String task, {bool? rescue, bool? force}) async {
    final removed = await super.removeTask(task, rescue: rescue, force: force);
    await onceRemoved?.call();
    return removed;
  }
}

/// A task made without a gate, in an empty folder, is started again as it was made; every other one as it stands, and
/// none without the folder of its machine it was given.
void main() {
  const vm = Machine(name: 'vm', kind: 'unix', socketPath: '/run/vm.sock');

  /// A stopped task of the project checkout, which has two repositories, whose machine recorded [workspace] for it and
  /// says it was given the folder [folder].
  Task task(String? workspace, {String? folder, bool running = false}) => Task.from(
    said(contract.Task.fromJson, <String, dynamic>{
      ...wire(World.aTask('porelo-checkout-shell', 'checkout', mode: 'UNATTENDED'))..remove('workspace'),
      'running': running,
      'repository': 'payments-api',
      'workspace': ?workspace,
      if (folder != null) 'hostDirectory': {'path': folder},
    }),
  );

  Future<({_Changing backend, Machines machines, FleetModel fleet, Operations operations, Task task})> on(
    String? workspace, {
    Set<String>? only,
    String? folder,
    bool running = false,
  }) async {
    final backend = _Changing([task(workspace, folder: folder, running: running)]);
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
    ({_Changing backend, Machines machines, FleetModel fleet, Operations operations, Task task}) it, {
    Future<void> Function()? whileAsked,
  }) async {
    var asked = false;
    await DaemonLife(machines: it.machines, operations: it.operations).recreate(
      it.task,
      machine: vm,
      fleet: it.fleet,
      confirm: (_) async {
        await whileAsked?.call();
        return asked = true;
      },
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
      await StartRun(
        machines: unattended.machines,
        operations: unattended.operations,
        starting: starting,
        shell: shell,
        signInOn: (signIn, _) => signIn,
        notWatchedYet: (_) {},
        refusedLate: (_) {},
        changed: () {},
        open: () => true,
      ).again(vm, unattended.task, confirm: (_) async => true);
      expect(unattended.backend.starts.single.repository, noGate ? isNull : 'payments-api');
      expect(unattended.backend.startedNoGate, [noGate]);
    }
  });

  group('a task the window cannot name for the new start', () {
    void nothingHappened(_Changing backend) {
      expect(backend.stops, isEmpty);
      expect(backend.removals, isEmpty);
      expect(backend.starts, isEmpty);
    }

    Task unnamed(Map<String, dynamic> without, {bool running = false}) =>
        Task.from(said(contract.Task.fromJson, <String, dynamic>{...wire(task('own', running: running)), ...without}));
    const cases = {
      'the machine does not say its name within the project': {'task': ''},
      'the machine lists no project it could start in': {'project': 'gone'},
    };

    for (final MapEntry(key: why, value: without) in cases.entries) {
      // Harm: the work is removed and nothing can be started in its place.
      test('is held before anything is asked: $why', () async {
        final it = await on('own');
        it.backend.publish([unnamed(without)]);
        await pumpEventQueue();
        final asked = await recreate((
          backend: it.backend,
          machines: it.machines,
          fleet: it.fleet,
          operations: it.operations,
          task: it.fleet.tasks.single,
        ));
        expect(asked, isFalse);
        nothingHappened(it.backend);
        expect(it.fleet.status, contains('was not removed: $why.'));
      });

      test('is held after the question: $why', () async {
        final it = await on('own');
        await recreate(
          it,
          whileAsked: () async {
            it.backend.publish([unnamed(without)]);
            await pumpEventQueue();
          },
        );
        nothingHappened(it.backend);
        expect(it.fleet.status, contains('was not removed: $why.'));
      });
    }

    // Harm: the new start goes to a project nobody chose.
    test('is not started where its project went with the removal, and that is said', () async {
      final it = await on('own');
      it.backend.onceRemoved = () async {
        it.backend
          ..theProjectsItHas = []
          ..publish([]);
        await pumpEventQueue();
      };
      await recreate(it);
      expect(it.backend.removals, hasLength(1));
      expect(it.backend.starts, isEmpty);
      expect(it.fleet.status, contains('was removed and was not started again: the machine lists no project'));
    });
  });

  group('the folder of the machine a task was given', () {
    const folder = '/srv/exchange ';
    const every = {'Gate', 'Projects', 'HostDirectory'};
    const workspaces = ['none', 'own', 'foreign', 'readOnly', 'allRepositories', null];

    void nothingHappened(_Changing backend) {
      expect(backend.stops, isEmpty);
      expect(backend.removals, isEmpty);
      expect(backend.starts, isEmpty);
    }

    // Harm: the task is made again without its folder, or the folder is given without the acceptance.
    test('goes into the new start with the acceptance, exactly as the machine said it', () async {
      for (final workspace in workspaces) {
        final it = await on(workspace, only: every, folder: folder);
        expect(await recreate(it), isTrue);
        expect(it.backend.removals, hasLength(1));
        expect(it.backend.startedHostFolders, [(folder: folder, accepted: true)]);
      }
    });

    // Harm: the task is made again without its folder, and nobody is told.
    test('holds the task where its machine gives folders and does not say this one\'s', () async {
      for (final workspace in workspaces) {
        final it = await on(workspace, only: every);
        expect(await recreate(it), isFalse, reason: 'nothing to agree to: $workspace');
        nothingHappened(it.backend);
        expect(it.fleet.status, contains('was not removed'));
        expect(it.fleet.status, contains('does not say'));
      }
    });

    // Harm: the task is removed before the machine refuses to give the folder again.
    test('holds the task where its machine names it and gives no folders now', () async {
      for (final workspace in workspaces) {
        final it = await on(workspace, only: {'Gate', 'Projects'}, folder: folder);
        expect(await recreate(it), isFalse, reason: 'nothing to agree to: $workspace');
        nothingHappened(it.backend);
        expect(it.fleet.status, contains('was not removed'));
        expect(it.fleet.status, contains(folder));
      }
    });

    // Harm: every task of a machine that never gave a folder is held for one it cannot have.
    test('not said is not known only of a machine that offers the function; of any other the task has none', () async {
      final offering = await on('own', only: every);
      expect(await recreate(offering), isFalse);
      nothingHappened(offering.backend);
      for (final workspace in ['none', 'own', 'foreign', 'readOnly', 'allRepositories']) {
        final without = await on(workspace, only: {'Gate', 'Projects'});
        expect(await recreate(without), isTrue, reason: workspace);
        expect(without.backend.removals, hasLength(1));
        expect(without.backend.startedHostFolders, [(folder: null, accepted: false)]);
      }
    });

    test('is none where the machine says that the task has none', () async {
      for (final only in [
        every,
        {'Gate', 'Projects'},
      ]) {
        final it = await on('own', only: only, folder: '');
        expect(await recreate(it), isTrue);
        expect(it.backend.removals, hasLength(1));
        expect(it.backend.startedHostFolders, [(folder: null, accepted: false)]);
      }
    });

    // Harm: the person accepted one folder, and another one is given, or the task is removed for one that is gone.
    test('is the one shown in the question, else nothing is removed and why is said', () async {
      for (final now in ['/srv/other', '', null]) {
        final it = await on('own', only: every, folder: folder);
        await recreate(
          it,
          whileAsked: () async {
            it.backend.publish([task('own', folder: now)]);
            await pumpEventQueue();
          },
        );
        nothingHappened(it.backend);
        expect(it.fleet.status, contains('was not removed'), reason: 'now $now');
      }
      final none = await on('own', only: every, folder: '');
      await recreate(
        none,
        whileAsked: () async {
          none.backend.publish([task('own', folder: folder)]);
          await pumpEventQueue();
        },
      );
      nothingHappened(none.backend);
      expect(none.fleet.status, contains('was not removed'));
    });

    // Harm: the machine changed what it says while the task was being stopped, and the work is removed all the same.
    test('is looked at again after the stop, before the removal', () async {
      final it = await on('own', only: every, folder: folder, running: true);
      it.backend.whileStopping = () async {
        it.backend.publish([task('own', folder: '/srv/other')]);
        await pumpEventQueue();
      };
      await recreate(it);
      expect(it.backend.stops, hasLength(1));
      expect(it.backend.removals, isEmpty);
      expect(it.backend.starts, isEmpty);
      expect(it.fleet.status, contains('was not removed'));
    });

    // Harm: the task is removed on what the machine said before the stop, which it may not say any more.
    test('is not known where the list cannot be read after the stop, and nothing is removed', () async {
      final it = await on('own', only: every, folder: folder, running: true);
      it.backend.whileStopping = () async => it.backend.unreadable = true;
      await recreate(it);
      expect(it.backend.stops, hasLength(1));
      expect(it.backend.removals, isEmpty);
      expect(it.backend.starts, isEmpty);
      expect(it.fleet.status, contains('could not be read'));
    });

    // Harm: the task is removed for a folder no machine can give, and the start that follows is refused.
    test('holds the task where it is no whole path', () async {
      final it = await on('own', only: every, folder: 'srv/exchange');
      expect(await recreate(it), isFalse);
      nothingHappened(it.backend);
      expect(it.fleet.status, contains('does not say'));
    });

    // Harm: a task of the same name made elsewhere meanwhile is taken for the one the person said yes to.
    test('is looked at once more before the start', () async {
      final it = await on('own', only: every, folder: folder);
      it.backend.onceRemoved = () async {
        it.backend.publish([task('own', folder: '/srv/other')]);
        await pumpEventQueue();
      };
      await recreate(it);
      expect(it.backend.removals, hasLength(1));
      expect(it.backend.starts, isEmpty);
      expect(it.fleet.status, contains('was removed and was not started again'));
    });

    // Harm: the yes for one machine removes the work of the one that took its place.
    test('counts for nothing once its machine was connected anew or forgotten', () async {
      for (final forgotten in [true, false]) {
        final it = await on('own', only: every, folder: folder);
        await recreate(
          it,
          whileAsked: () async {
            if (forgotten) return it.machines.forget(vm);
            await it.machines.disconnect(vm);
            await it.machines.reconnect(it.machines.all.firstWhere((each) => each.name == 'vm'));
            await pumpEventQueue();
          },
        );
        nothingHappened(it.backend);
      }
    });

    // Harm: a stopped task is given its folder a second time without a reminder, which the machine refuses.
    test('is not sent when the task is started again: the machine kept it', () async {
      final it = await on('own', only: every, folder: folder);
      await it.fleet.startAgain(it.task);
      expect(it.backend.startedAgain, hasLength(1));
      expect(it.backend.startedHostFolders, isEmpty);
    });
  });
}
