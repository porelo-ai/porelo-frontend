import 'package:flutter/material.dart';

import '../../app/attention.dart';
import '../../app/commands.dart';
import '../../app/fleet_model.dart';
import '../../app/host_runs.dart';
import '../../app/machines.dart';
import '../facts_page.dart';
import '../machines_page.dart';
import '../shell_services.dart';

/// The facts of *My machines*: how many there are, how many answer, and the work that waits.
class MachinesFacts extends StatelessWidget {
  /// The facts page of the machines in [services], with the commands of the frame in [commands].
  const MachinesFacts({
    required this.services,
    required this.hostRuns,
    required this.attention,
    required this.commands,
    required this.inOrganization,
    super.key,
  });

  /// What the frame renders and acts on.
  final ShellServices services;

  /// The preparations of hosts running here.
  final HostRuns hostRuns;

  /// What waits for somebody on the machines.
  final Attention attention;

  /// Every command of the frame, of which the page offers some.
  final List<Command> commands;

  /// Whether this computer reads an organization, whose own page prepares its machines.
  final bool inOrganization;

  @override
  Widget build(BuildContext context) {
    final machines = services.machines;
    final answering = machines.all
        .where((machine) => machines.watching(machine)?.reachability == Reachability.connected)
        .length;
    // This computer without a Porelo has nothing to read.
    final asked = machines.all.where((machine) => !machines.lacksPorelo(machine));
    final read =
        asked.isEmpty || answering > 0 && asked.every((machine) => machines.watching(machine)?.listRead ?? false);
    // A VM the person stopped is no fault: what is not read for it alone is said without a warning.
    final silent = asked.where((machine) => !(machines.watching(machine)?.listRead ?? false) || answering == 0);
    final onlyStopped = silent.isNotEmpty && silent.every(machines.stoppedVm);
    final notRead = onlyStopped
        ? 'not read while ${silent.map((machine) => machine.name).join(', ')} is stopped'
        : 'not read — no complete answer from the machines';
    final rows = machinesPageRows(machines, hostRuns);
    return FactsPage(
      title: 'My machines',
      highlight: services.shell.highlight,
      settings: services.settings,
      explanationId: 'machines',
      explanation: const [
        (
          title: 'What is in My machines?',
          words: 'Where work runs. Its projects are under My projects, and its work under Work.',
        ),
      ],
      facts: [
        (
          label: 'Machines',
          value:
              '${rows.preparations.length + listedMachines(machines).where((machine) => !rows.preparations.any((run) => run.name == machine.name)).length}',
          known: true,
        ),
        (label: 'State', value: '$answering answering · ${rows.preparations.length} in preparation', known: true),
        (
          label: 'Work',
          value: read
              ? '${attention.machinesOnce.fold<int>(0, (sum, machine) => sum + (machines.watching(machine)?.tasks.length ?? 0))}'
              : notRead,
          known: read || onlyStopped,
        ),
        (label: 'Needs you', value: read ? '${attention.needingSomebody}' : notRead, known: read || onlyStopped),
      ],
      commands: [
        ...commands.where(
          (command) =>
              {'machines.add', 'refresh.all'}.contains(command.id) || command.id == 'host.prepare' && !inOrganization,
        ),
      ],
      primary: 'machines.add',
    );
  }
}
