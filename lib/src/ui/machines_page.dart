import 'dart:async';

import 'package:flutter/material.dart';

import '../app/host_runs.dart';
import '../app/host_session.dart';
import '../app/host_progress.dart';
import '../app/tunnel.dart' show TunnelState;

import '../app/fleet_model.dart';
import '../app/machines.dart';
import '../app/session.dart';
import '../app/commands.dart';
import 'machine_details_dialog.dart';
import 'command_menu.dart';
import 'expandable_list_row.dart';
import 'host_dialog.dart';
import 'tokens.dart';
import 'filtered_list_section.dart';

/// Lists preparations and machines once for both the page and its navigation count.
({List<HostPreparation> preparations, List<Machine> machines}) machinesPageRows(Machines machines, HostRuns? hostRuns) {
  final preparations = hostRuns?.preparing ?? <HostPreparation>[];
  final preparingNames = preparations.map((run) => run.name).toSet();
  return (
    preparations: preparations,
    machines: machines.all.where((machine) => !preparingNames.contains(machine.name)).toList(),
  );
}

/// Machines, with navigation and operations on every row.
class MachinesPage extends StatelessWidget {
  /// Creates the Machines list and its setup entry points.
  const MachinesPage({
    required this.machines,
    required this.onAdd,
    required this.onDetails,
    required this.onForget,
    this.hostCommands,
    this.hostRuns,
    this.onHostProtocol,
    this.openTerminal,
    this.prepareServer,
    this.readHostProgress,
    this.removeFromOrganization,
    super.key,
  });

  /// The watched machines and their daemon state.
  final Machines machines;

  /// Opens the machine setup entry point.
  final VoidCallback onAdd;

  /// Opens the selected machine page.
  final void Function(Machine machine) onDetails;

  /// Previews forgetting this specific machine.
  final void Function(Machine machine) onForget;

  /// Creates the commands for this host.
  final List<Command> Function(Machine machine)? hostCommands;

  /// The retained server preparation runs.
  final HostRuns? hostRuns;

  /// Opens a retained setup protocol.
  final void Function(HostPreparation run)? onHostProtocol;

  /// The injected terminal boundary for machine operations.
  final OpenTerminal? openTerminal;

  /// The server preparation command and its refusal.
  final Command? prepareServer;

  /// The function that reads a connected host's organization status before Porelo is taken off it.
  final Future<HostProgress> Function(String host)? readHostProgress;

  /// Takes a machine confirmed down off the organization's list; answers a refusal's words, or null.
  final Future<String?> Function(String host)? removeFromOrganization;

  @override
  Widget build(BuildContext context) {
    final rows = machinesPageRows(machines, hostRuns);
    return ListView(
      key: const Key('machine-tree'),
      padding: const EdgeInsets.all(Space.normal),
      children: [
        FilteredListSection(
          title: 'My machines',
          storageId: 'machines',
          drawnCommands: [?prepareServer],
          actions: [
            FilledButton.icon(
              key: const Key('machines-add'),
              onPressed: onAdd,
              icon: const Icon(Icons.add),
              label: const Text('Add a machine'),
            ),
            if (prepareServer case final command?)
              if (command.visible)
                Tooltip(
                  message: command.unavailable ?? command.label,
                  child: OutlinedButton(
                    key: const Key('host.prepare'),
                    onPressed: command.available ? command.run : null,
                    child: Text(command.label),
                  ),
                ),
          ],
          rows: [
            for (final run in rows.preparations)
              (
                words: '${run.name} ${hostPreparationWords(run)}',
                child: _HostPreparationRow(
                  key: ValueKey('host-preparing ${run.project}'),
                  run: run,
                  open: onHostProtocol == null ? null : () => onHostProtocol!(run),
                  actions: hostRecoveryCommands(
                    run: run,
                    access: hostRuns?.hostAccess,
                    goOn: () => unawaited(hostRuns!.resume(run)),
                    takeDown: () => unawaited(
                      openHostTakeDownDialog(
                        context,
                        project: run.project,
                        machines: machines,
                        settings: machines.settings,
                        hostRuns: hostRuns,
                        readHostProgress: readHostProgress,
                        openTerminal: openTerminal,
                        removeFromOrganization: removeFromOrganization,
                      ),
                    ),
                  ),
                ),
              ),
            for (final machine in listedMachines(machines))
              if (!rows.preparations.any((run) => run.name == machine.name))
                (words: '${machine.name} ${machine.where}', child: _row(context, machine)),
          ],
        ),
      ],
    );
  }

  Widget _row(BuildContext context, Machine machine) {
    final watched = machines.all.contains(machine);
    final fleet = watched ? machines.watching(machine) : null;
    final tunnel = watched ? machines.tunnels.of(machine) : null;
    void open() => onDetails(machine);

    final identity = machine.name;
    final thisComputer = machine.isAlwaysListed;
    final actions = <Command>[
      listOpenCommand(label: 'Open the machine', home: Home.machineRow, open: open),
      ...?hostCommands?.call(machine),
      if (watched && !thisComputer)
        connectionCommand(
          machine: machine,
          run: () => unawaited(machine.disconnected ? machines.reconnect(machine) : machines.disconnect(machine)),
        ),
      if (watched &&
          hostRuns != null &&
          machine.kind == 'host' &&
          machines.settings.hostUp(machine.hostProject) != null)
        runHostSetupAgainCommand(
          project: machine.hostProject,
          hostRuns: hostRuns!,
          run: () => unawaited(
            askToRunSetupAgain(
              context,
              host: machine.name,
              people: machines.settings.hostUp(machine.hostProject)?.preparationSettings.people,
              run: (people) => unawaited(hostRuns!.again(machine.hostProject, people: people)),
            ),
          ),
        ),
      if (watched)
        forgetMachineCommand(
          forget: () => onForget(machine),
          canForget: machines.all.length > 1,
          machine: machine,
          hostRuns: hostRuns,
        ).unless(thisComputer ? 'this computer is always listed' : null),
    ];
    return ItemListRow(
      key: ValueKey('machines-row $identity'),
      bodyKey: ValueKey('tree-machine $identity'),
      titleKey: ValueKey('rail-machine ${machine.name}'),
      title: thisComputer ? 'This computer' : machine.name,
      subtitle: machines.stoppedVm(machine)
          ? '${machine.where} · Stopped'
          : machineRowWords(
              where: machine.where,
              tunnelUp: tunnel?.state == TunnelState.up,
              tunnelWords: machine.disconnected ? null : tunnel?.words,
              tunnelProblem: machine.disconnected ? null : tunnel?.problem,
              fleet: machine.serverOnly
                  // Prepared with no project, it has no daemon to answer by design; a project put on it brings one.
                  ? noProjectYet
                  : machine.disconnected
                  ? 'Not connected'
                  : fleet?.reachability == Reachability.connected
                  ? 'Connected'
                  : (fleet?.answered ?? false)
                  ? 'Not connected; state unknown'
                  : 'not connected yet',
            ),
      leading: const Icon(Icons.dns_outlined),
      onOpen: open,
      menu: CommandMenu(
        key: ValueKey('machines-menu $identity'),
        commands: actions,
        tooltip: 'What can be done with ${machine.name}',
      ),
    );
  }
}

/// A preparation's state in a word, wherever its row appears.
String hostPreparationWords(HostPreparation run) => run.interrupted
    ? 'Interrupted'
    : run.needsYou
    ? 'Needs you'
    : run.ready
    ? 'Setting up again'
    : run.session.state == HostRunState.busy
    ? 'Still running'
    : !run.running
    ? 'Stopped'
    : 'In preparation';

Command _hostProtocol(HostPreparation run, VoidCallback? open) =>
    (run.needsYou && !run.ready
            ? hostPreparationCommand(project: run.project, open: open ?? () {}, home: Home.machineRow)
            : hostProtocolCommand(project: run.project, open: open ?? () {}))
        .unless(open == null ? 'machine setup is unavailable here' : null);

/// A preparation's state at a glance, beside its words: a small turning ring while it works, a person where it waits
/// for one, a pause where it stopped, a warning where it was interrupted.
class HostPreparationMark extends StatelessWidget {
  /// Shows [run]'s state.
  const HostPreparationMark(this.run, {super.key});

  /// The preparation.
  final HostPreparation run;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: Sizes.rowIcon,
    child: run.interrupted
        ? Icon(Icons.warning_amber_outlined, size: Sizes.rowIcon, color: Theme.of(context).colorScheme.error)
        : run.needsYou
        ? const Icon(Icons.person_outline, size: Sizes.rowIcon)
        // A run that stopped, refused or unreachable, does not turn as if it worked.
        : !run.running
        ? const Icon(Icons.pause_circle_outline, size: Sizes.rowIcon)
        : const CircularProgressIndicator(strokeWidth: Sizes.spinnerStroke, semanticsLabel: 'In preparation'),
  );
}

class _HostPreparationRow extends StatelessWidget {
  const _HostPreparationRow({required this.run, required this.actions, this.open, super.key});
  final HostPreparation run;
  final List<Command> actions;
  final VoidCallback? open;

  @override
  Widget build(BuildContext context) {
    final command = _hostProtocol(run, open);
    final detail = run.problem ?? run.session.fix ?? run.session.stepText;
    return ItemListRow(
      leading: HostPreparationMark(run),
      title: run.name,
      subtitle: [hostPreparationWords(run), if (detail.isNotEmpty) detail].join(' · '),
      onOpen: command.available ? command.run : null,
      menu: CommandMenu(commands: [command, ...actions], tooltip: 'Setup of ${run.name}'),
    );
  }
}

/// A machine's line: where it is, how its connection stands, and a problem once, whichever says it.
@visibleForTesting
String machineRowWords({
  required String where,
  required bool tunnelUp,
  required String? tunnelWords,
  required String? tunnelProblem,
  required String fleet,
}) => [
  if (where.isNotEmpty) where,
  tunnelWords ?? (tunnelUp ? 'Connected' : fleet),
  if (tunnelProblem != null && tunnelProblem != tunnelWords) tunnelProblem,
].join(' · ');
