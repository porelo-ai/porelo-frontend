// Linux only: it stands a daemon on a unix socket, which dart:io cannot open on Windows.
@Tags(<String>['linux'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/attention.dart';
import 'package:porelo_frontend/src/app/device_key.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';
import 'package:porelo_frontend/src/app/fleet_model.dart';
import 'package:porelo_frontend/src/app/hand_in.dart';
import 'package:porelo_frontend/src/app/machine_tools.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/operations.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/start_work.dart';
import 'package:porelo_frontend/src/app/work_held.dart';
import 'package:porelo_mock/machine.dart';
import 'package:porelo_mock/mock_daemon.dart';

import '../support/signed_host.dart' show RecordingTunnels;

/// What the window asks of a machine that offers only the core while a person connects to it, looks at its page and at
/// a task, and opens the start form.
void main() {
  // Harm: every machine that offers little is asked, again and again, for what it said it does not have.
  test('nothing beyond the core reaches its socket', () async {
    final daemon = MockDaemon()..offered = {'TaskControl'};
    await daemon.start();
    final stood = MockMachine(daemon, situation: 'work', pace: Duration.zero);
    addTearDown(() async {
      await stood.close();
      await daemon.stop();
    });

    final settings = Settings(MemorySettingsStore());
    addTearDown(settings.dispose);
    await settings.load();
    final machines = Machines(
      settings,
      reach: (machine) => PoreloBackend(Backend(socketPath: daemon.socketPath, label: machine.name)),
      tunnels: RecordingTunnels(),
    );
    addTearDown(machines.dispose);
    await machines.load();
    const machine = Machine(name: 'orchard', kind: 'unix', socketPath: '/run/orchard.sock');
    await machines.add(machine);
    final fleet = machines.watching(machine)!;
    await fleet.untilLimitsAsked().timeout(const Duration(seconds: 10));
    await fleet.untilAsked();
    await fleet.refresh();
    expect(fleet.reachability, Reachability.connected);
    expect((fleet.limitsProblem, fleet.settingsProblem, fleet.mailboxes.problem), (null, null, null));
    final attention = Attention(machines, settings, Operations());
    addTearDown(attention.dispose);
    expect(attention.unlistedMessages, isEmpty);

    // Its page.
    final tools = MachineTools(MemoryDeviceKeyStore());
    addTearDown(tools.dispose);
    await tools.readiness.look(fleet.backend);
    await tools.vault.lookAt(fleet.backend, machine.name);
    await tools.inventory.load(fleet.backend);
    await tools.authentication.look(fleet.backend);
    expect((tools.readiness.problem, tools.vault.problem, tools.authentication.problem), (null, null, null));

    // A task.
    final task = fleet.tasks.firstWhere((each) => each.running);
    final held = WorkHeld();
    addTearDown(held.dispose);
    await held.look(fleet.backend, task.name);
    final handed = HandInRecord();
    addTearDown(handed.dispose);
    await handed.look(fleet.backend, task.name);
    expect((held.problem, handed.problem), (null, null));

    // The start form.
    final starting = StartWork();
    addTearDown(starting.dispose);
    await starting.open(fleet.backend, fleet.listedProjects.firstWhere((each) => each.canStartWork));
    expect(starting.problem, isNull);
    expect(starting.withoutAGate, isTrue);

    expect(daemon.asked.keys, everyElement(startsWith('TaskControl/')));
    expect(daemon.asked, contains('TaskControl/CanStart'));
  });
}
