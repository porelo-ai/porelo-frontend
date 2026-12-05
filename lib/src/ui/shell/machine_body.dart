import 'package:flutter/material.dart';

import '../../app/commands.dart';
import '../../app/fleet_model.dart';
import '../../app/host_progress.dart';
import '../../app/machine_tools.dart';
import '../../app/machines.dart';
import '../../app/organization_source.dart';
import '../../app/shell_model.dart';
import '../machine_details_page.dart';
import '../organization_host_pages.dart';
import '../shell_services.dart';
import '../../app/vault.dart';

/// What the machine's page shows when it is a machine's own page or a project's page on it: the project's page where
/// a project is open, else the machine's, as the organization's page of it where its card names one.
class MachineBody extends StatelessWidget {
  /// The page of [selected], or of the machine the shell's item names; [fleet] is the selected machine's.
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
    required this.keepTheVaultButtonTrue,
    required this.allCommands,
    required this.menuOf,
    required this.scopeProblem,
    required this.openPageProject,
    required this.toolsFor,
    required this.vaultButtons,
    required this.onePageOf,
    required this.waitWords,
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

  /// Keeps the vault's button true to a machine's vault.
  final void Function(Machine machine, FleetModel fleet) keepTheVaultButtonTrue;

  /// Every command of the frame.
  final List<Command> Function() allCommands;

  /// A machine's menu.
  final List<Command> Function(Machine machine) menuOf;

  /// Why a command cannot act on the item the page is about, or null.
  final String? Function(Command command) scopeProblem;

  /// Opens a project's page on a machine, from the place named.
  final void Function(Machine machine, String project, {ShellPlace? from}) openPageProject;

  /// The tools of a machine.
  final MachineTools Function(Machine machine) toolsFor;

  /// A machine's vault buttons.
  final Widget Function(Machine machine, FleetModel fleet, Vault vault) vaultButtons;

  /// An organization's page of a host, with the machine's page in it.
  final Widget Function(String host, {Widget? work, List<({String name, Widget row})>? machineProjects}) onePageOf;

  /// What a project waits for on a machine, in words.
  final String? Function(Machine machine, String project) waitWords;

  @override
  Widget build(BuildContext context) {
    final machine = services.shell.itemMachine ?? selected;
    final watched = services.machines.all.contains(machine);
    final projectName = services.shell.itemProject ?? fleet?.selectedProject?.name;
    final project = projectsOnMachine(
      services.machines,
      machine,
    ).where((project) => project.name == projectName).firstOrNull;
    // A project's page whose project went - removed, cleared - goes back to the
    // list of projects rather than showing its machine's page under the project's name (walk 9).
    if (services.shell.section == Section.project && project == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (shellMounted() &&
            services.shell.section == Section.project &&
            (services.shell.itemProject ?? selectedProjectName()) == projectName) {
          services.shell.goTo(Section.projects);
        }
      });
    }
    if (services.shell.section == Section.project && project != null) {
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
    final own = services.machines.watching(machine);
    if (own != null) keepTheVaultButtonTrue(machine, own);
    final onOrg = onOrganizationsPage(machine);
    final details = MachineDetailsPage(
      key: ValueKey('machine ${machine.name}'),
      embedded: onOrg,
      machine: machine,
      machines: services.machines,
      commands: watched
          ? [
              // Stopping everything first: dangerous entries go last in the order they come, so it leads clearing
              // and forgetting there.
              for (final command in [
                ...allCommands().where((command) => command.id == 'machine.panic'),
                ...menuOf(machine),
              ])
                command.unless(scopeProblem(command)),
            ]
          : const [],
      highlight: highlight,
      onShown: services.shell.shown,
      onBack: () => services.shell.goTo(Section.machines),
      onProject: (project) => openPageProject(machine, project, from: ShellPlace(Section.machine, machine: machine)),
      projectCommands: (project) => pageProjectCommands(machine, project),
      tools: own != null ? vaultButtons(machine, own, toolsFor(machine).vault) : null,
    );
    return onOrg
        ? onePageOf(
            machine.hostCard!.name,
            work: details,
            machineProjects: machineProjectRows(
              machine: machine,
              machines: services.machines,
              onProject: (project) =>
                  openPageProject(machine, project, from: ShellPlace(Section.machine, machine: machine)),
              projectCommands: (project) => pageProjectCommands(machine, project),
              waits: (project) => waitWords(machine, project.name),
            ),
          )
        : details;
  }
}
