import 'package:flutter/material.dart';

import '../../app/commands.dart';
import '../../app/fleet_model.dart';
import '../../app/host_progress.dart';
import '../../app/machines.dart';
import '../../app/organization_source.dart';
import '../../app/shell_model.dart';
import '../organization_host_pages.dart';
import '../shell_services.dart';

/// A project's page on one machine.
class MachineBody extends StatelessWidget {
  /// The page of the project open on [selected], or on the machine the shell's item names; [fleet] is the selected
  /// machine's.
  const MachineBody({
    required this.selected,
    required this.fleet,
    required this.highlight,
    required this.services,
    required this.organization,
    required this.hostConnections,
    required this.projectOpenedAt,
    required this.projectFrom,
    required this.shellMounted,
    required this.selectedProjectName,
    required this.pageProjectCommands,
    required this.projectPage,
    required this.onOrganizationsPage,
    super.key,
  });

  /// The selected machine, which a shell item names another of.
  final Machine selected;

  /// What watches the selected machine.
  final FleetModel? fleet;

  /// The command or row to highlight, in a guided walk.
  final String? highlight;

  /// What the frame renders and acts on.
  final ShellServices services;

  /// The organization this computer reads, where it reads one.
  final Organization? organization;

  /// This person's connections to the hosts, where there are any.
  final HostConnections? hostConnections;

  /// The place the project's page was opened at.
  final ShellPlace? projectOpenedAt;

  /// The machine place the project's page was opened from, where it was.
  final ShellPlace? projectFrom;

  /// Whether the frame still stands, for what runs after a frame.
  final bool Function() shellMounted;

  /// The name of the project the selected machine has selected, where it has one.
  final String? Function() selectedProjectName;

  /// The menu of a project on a machine.
  final List<Command> Function(Machine machine, ProjectOnScreen project) pageProjectCommands;

  /// A project's page on a machine.
  final Widget Function(
    Machine machine,
    ProjectOnScreen project,
    List<Command> commands,
    String? highlight, {
    ShellPlace? from,
    HostProgress? progress,
    String? notRead,
  })
  projectPage;

  /// Whether a machine's page is its organization's page of it.
  final bool Function(Machine machine) onOrganizationsPage;

  @override
  Widget build(BuildContext context) {
    final machine = services.shell.itemMachine ?? selected;
    final projectName = services.shell.itemProject ?? fleet?.selectedProject?.name;
    final project = projectsOnMachine(
      services.machines,
      machine,
    ).where((project) => project.name == projectName).firstOrNull;
    // A project's page whose project went - removed, cleared - goes back to the
    // list of projects rather than showing its machine's page under the project's name (walk 9).
    if (project == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (shellMounted() &&
            services.shell.section == Section.project &&
            (services.shell.itemProject ?? selectedProjectName()) == projectName) {
          services.shell.goTo(Section.projects);
        }
      });
      return const SizedBox.shrink();
    }
    final commands = pageProjectCommands(machine, project);
    final from = identical(projectOpenedAt, services.shell.place) && projectFrom?.machine?.name == machine.name
        ? projectFrom
        : null;
    if (from != null && onOrganizationsPage(machine)) {
      return HostProgressReading(
        key: ValueKey('project-on-machine ${machine.name}/${project.name}'),
        organization: organization!,
        connections: hostConnections,
        host: machine.hostCard!.name,
        builder: (context, progress, why) =>
            projectPage(machine, project, commands, highlight, from: from, progress: progress, notRead: why),
      );
    }
    return projectPage(machine, project, commands, highlight, from: from);
  }
}
