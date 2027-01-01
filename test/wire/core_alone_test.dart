// Linux only: it stands a daemon on a unix socket, which dart:io cannot open on Windows.
@Tags(<String>['linux'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/task_control.dart' show TaskControlContract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/central_release.dart';
import 'package:porelo_frontend/src/app/daemon_life.dart';
import 'package:porelo_frontend/src/app/device_key.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';
import 'package:porelo_frontend/src/app/fleet_model.dart';
import 'package:porelo_frontend/src/app/hand_in.dart';
import 'package:porelo_frontend/src/app/logs.dart';
import 'package:porelo_frontend/src/app/machine_functions.dart';
import 'package:porelo_frontend/src/app/machine_watch.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/operations.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/app/start_work.dart';
import 'package:porelo_frontend/src/app/work_actions.dart';
import 'package:porelo_frontend/src/app/work_held.dart';
import 'package:porelo_frontend/src/client/porelo_session.dart';
import 'package:porelo_frontend/src/ui/log_view.dart' show taskLog;
import 'package:porelo_frontend/src/wire/backend.dart';
import 'package:porelo_mock/machine.dart';
import 'package:porelo_mock/mock_daemon.dart';

import '../features/support/world.dart' show FakeTunnels;

/// Counts, at the daemon, what opening the pages and using the actions of a machine asks of it, where it offers the
/// core alone: a call of anything else is refused there, which a person meets as a page or a button that fails.
void main() {
  test('against the core alone the pages and actions ask nothing beyond the core', () async {
    final daemon = MockDaemon();
    await daemon.start();
    final mock = MockMachine(daemon, pace: Duration.zero);
    addTearDown(() async {
      await mock.close();
      await daemon.stop();
    });
    daemon.offered = {TaskControlContract.name};
    // Such a call is refused in the window already, so it never reaches the daemon's own count.
    final notSent = <String>[];
    PoreloSession.notSent = notSent.add;
    addTearDown(() => PoreloSession.notSent = null);

    final settings = Settings(MemorySettingsStore());
    final machines = Machines(
      settings,
      reach: (_) => PoreloBackend(Backend(socketPath: daemon.socketPath, label: 'mock')),
      tunnels: FakeTunnels(),
    );
    final shell = ShellModel();
    final starting = StartWork();
    final held = WorkHeld();
    final handIns = HandInRecord();
    final logs = Logs();
    final watch = MachineWatch(
      machines: machines,
      shell: shell,
      keys: MemoryDeviceKeyStore.new,
      homeserversChanged: () {},
      centralReleases: CentralReleases(),
      leaveSignIns: () {},
      forgetPages: (_) {},
      sectionReadAt: {},
      identitiesHere: () => null,
      readIdentitiesHere: () async {},
      hostConnections: () => null,
      organization: () => null,
      dropOriginsNotOf: (_) {},
      leaveMachines: () {},
      changed: () {},
      afterTheFrame: (run) => run(),
      daemonLife: () => DaemonLife(machines: machines, operations: Operations()),
      goToHealth: () {},
      notWatchedYet: (_) {},
      unlock: (_) async {},
      open: () => true,
    );
    addTearDown(() {
      watch.dispose();
      logs.dispose();
      handIns.dispose();
      held.dispose();
      starting.dispose();
      shell.dispose();
      machines.dispose();
      settings.dispose();
    });

    final machine = machines.current;
    final fleet = machines.of(machine);
    await fleet.untilAsked();
    expect(fleet.reachability, Reachability.connected);
    await fleet.refresh();

    // Every page, asked for whether it is there or not: a kept place asks for one that is gone.
    for (final section in MachineSection.values) {
      await watch.readMachineSection(machine, section);
    }
    await watch.checkFirstTime(machine);

    // A task's page, its log, and what is done with the task.
    final task = fleet.tasks.firstWhere((each) => each.running);
    fleet.selectTask(task.name);
    WorkActions(
      machines: machines,
      shell: shell,
      starting: starting,
    ).openWork(held: held, handIns: handIns, notWatchedYet: ([_]) => fail('it is watched'));
    final tail = logs.open(
      fleet.backend,
      task.name,
      taskLog,
      machine: 'here',
      earlierLines: hasPart(fleet, MachinePart.earlierLines),
    );
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(tail.wantsOlder, isFalse);
    await fleet.stopWork(task.name);
    await fleet.startAgain(fleet.tasks.firstWhere((each) => each.name == task.name));
    await fleet.removeEvenIfRunning(task.name);
    await Future<void>.delayed(const Duration(milliseconds: 300));

    expect(daemon.asked.keys, containsAll(['TaskControl/List', 'TaskControl/Stop', 'TaskControl/Remove']));
    expect({
      for (final MapEntry(:key, :value) in daemon.asked.entries)
        if (!key.startsWith('${TaskControlContract.name}/') && !key.endsWith('/Describe')) key: value,
    }, isEmpty);
    expect(notSent, isEmpty);
  });
}
