import 'package:flutter/material.dart';
import 'package:porelo_frontend/client.dart';

import '../../app/attention.dart';
import '../../app/fleet_model.dart';
import '../../app/forge_records.dart';
import '../../app/host_runs.dart';
import '../../app/machine_functions.dart' as functions;
import '../../app/machines.dart';
import '../../app/organization_source.dart';
import '../../app/shell_model.dart';
import '../block_shell.dart';
import '../machines_page.dart';
import '../organization_project_pages.dart';
import '../shell_rail.dart';
import '../shell_services.dart';
import '../work_page.dart';

/// The daily work, what needs a person, and setting up apart under them: the rail, drawn from what the window knows.
class RailPanel extends StatelessWidget {
  /// Constructor taking what the rail reads and the places and actions it leads to.
  const RailPanel({
    required this.width,
    required this.services,
    required this.attention,
    required this.forgeRecords,
    required this.hostRuns,
    required this.workView,
    required this.blocks,
    required this.organization,
    required this.heldConnections,
    required this.watchedNames,
    required this.hasMachineAdmins,
    required this.onPlace,
    required this.onGo,
    required this.onRefresh,
    super.key,
  });

  /// The width reserved for the tree.
  final double width;

  /// What the rail renders: the place, the machines.
  final ShellServices services;

  /// What waits on a person, and the counts of work.
  final Attention attention;

  /// The forges the machines keep, as known here.
  final ForgeRecords forgeRecords;

  /// The hosts being prepared.
  final HostRuns hostRuns;

  /// How the work page was left.
  final WorkView workView;

  /// The building blocks' rows and counts, where blocks are used.
  final BlockShell? blocks;

  /// The organization this computer reads, or null where there is none.
  final Organization? organization;

  /// The credentials the machine shown holds, read when the rail is drawn; null while they were not read.
  final List<CredentialRecord>? Function() heldConnections;

  /// The names of the machines watched now, read when the rail is drawn.
  final List<String> Function() watchedNames;

  /// Whether a machine is one an organization's card names.
  final bool Function(Machine machine) hasMachineAdmins;

  /// Chooses a place, keeping parents open in a phone drawer.
  final void Function(ShellPlace place, bool branch) onPlace;

  /// Navigates to a top-level page.
  final ValueChanged<Section> onGo;

  /// Asks every machine again.
  final VoidCallback onRefresh;

  String? _machineState(Machine machine) {
    if (!services.machines.all.contains(machine)) return 'Not connected yet';
    if (services.machines.lacksPorelo(machine)) return 'No Porelo';
    if (machine.serverOnly) return noProjectYet;
    if (services.machines.takingOff(machine)) return 'Being taken off';
    if (services.machines.stoppedVm(machine)) return 'Stopped';
    final tunnel = services.machines.tunnels.of(machine);
    final fleet = services.machines.watching(machine);
    return railMachineState(
      reach: fleet?.reachability ?? Reachability.unreachable,
      problem: tunnel?.problem,
      admitting: tunnel?.admitting ?? false,
      // Only a host that answers and says a restart hold stands: one that does not is never marked as restarted.
      restarted: fleet?.holds?.restart != null,
      held: fleet?.holds?.emergency != null || fleet?.holds?.host != null,
    );
  }

  /// The machines a forge can be read from: this computer without a Porelo names none.
  List<String> _asked() => [
    for (final name in watchedNames())
      if (!services.machines.all.any((each) => each.name == name && services.machines.lacksPorelo(each))) name,
  ];

  /// How many forges are known, or null where none is and not everything that could name one was read.
  int? _forges() {
    final held = heldConnections();
    final names = _asked();
    final known = centralForges(
      forgeRecords.kept,
      names,
      held ?? const <CredentialRecord>[],
      on: services.machines.current.name,
    ).length;
    return known == 0 && (held == null && names.isNotEmpty || machinesNotRead(forgeRecords.kept, names).isNotEmpty)
        ? null
        : known;
  }

  /// The machines whose forges or accounts were not read, so that the count is not taken for the whole.
  List<String> _forgesNotRead() {
    final names = _asked();
    final shown = services.machines.current.name;
    final notRead = machinesNotRead(forgeRecords.kept, names);
    final accounts = heldConnections() == null && names.contains(shown) && !notRead.contains(shown);
    return <String>[...notRead, if (accounts) shown];
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge(<Listenable>[
      attention,
      services.shell,
      services.machines,
      hostRuns,
      workView,
      ?blocks?.railChanges,
      ?organization,
      forgeRecords,
      for (final machine in services.machines.all) ?services.machines.watching(machine),
    ]),
    builder: (context, _) {
      final organization = this.organization;
      final rows = machinesPageRows(services.machines, hostRuns);
      // None chosen here is known, and the machines' projects are all there are.
      final fromOrganization = organization != null && !organization.noOrganization;
      final projectsRead =
          services.machines.all.every(services.machines.lacksPorelo) ||
          services.machines.all.any(
                (machine) => services.machines.watching(machine)?.reachability == Reachability.connected,
              ) &&
              attention.machinesOnce.every((machine) => services.machines.watching(machine)?.listRead ?? false);
      return ShellRail(
        section: services.shell.section,
        place: blocks?.rowPlace(services.shell.place) ?? services.shell.place,
        foldedOpen: services.shell.foldedOpen,
        onFold: services.shell.toggleFold,
        onPlace: onPlace,
        organizations: [?organization?.view],
        organizationsKnown: organization == null || organization.view != null || organization.noOrganization,
        machinesWithSections: {
          for (final machine in services.machines.all)
            if (!rows.preparations.any((run) => run.name == machine.name) && !services.machines.lacksPorelo(machine))
              machine.name,
        },
        machinesWithAdmins: {
          for (final machine in services.machines.all)
            if (hasMachineAdmins(machine)) machine.name,
        },
        hasSection: (name, section) =>
            functions.hasSection(switch (services.machines.all.where((machine) => machine.name == name).firstOrNull) {
              final machine? => services.machines.watching(machine),
              null => null,
            }, section),
        machineEntries: [
          for (final run in rows.preparations)
            (
              machine:
                  services.machines.all.where((machine) => machine.name == run.name).firstOrNull ??
                  Machine(name: run.name, socketPath: ''),
              state: hostPreparationWords(run),
            ),
          for (final machine in listedMachines(services.machines))
            if (!rows.preparations.any((run) => run.name == machine.name))
              (machine: machine, state: _machineState(machine)),
        ],
        running: !attention.workRead()
            ? null
            : <int>[
                for (final machine in attention.machinesOnce)
                  services.machines.watching(machine)?.tasks.where((task) => task.runningWork).length ?? 0,
              ].fold<int>(0, (sum, each) => sum + each),
        work: attention.workCount,
        workStopped: services.machines.onlyStoppedVm != null,
        needing: attention.needingCount,
        blocks: blocks?.rows ?? const [],
        machines:
            rows.preparations.length +
            listedMachines(services.machines)
                .where((row) => !rows.preparations.any((run) => run.name == row.name))
                .length,
        projects: (fromOrganization ? organization.view == null : !projectsRead)
            ? null
            : projectsInRail(
                organization?.view,
                fromOrganization: fromOrganization,
                onMachines: organization?.view != null
                    ? myMachineProjects(organization!.view!, services.machines).length
                    : listedMachines(
                        services.machines,
                      ).fold<int>(0, (count, machine) => count + projectsOnMachine(services.machines, machine).length),
              ),
        forges: _forges(),
        machinesNotRead: _forgesNotRead(),
        width: width,
        onGo: onGo,
        onRefresh: onRefresh,
      );
    },
  );
}
