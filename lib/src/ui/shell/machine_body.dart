import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart' show defaultProject;

import '../../app/commands.dart';
import '../../app/fleet_model.dart';
import '../../app/host_progress.dart';
import '../../app/machines.dart';
import '../../app/organization_source.dart';
import '../../app/shell_model.dart';
import '../machine_not_answering.dart';
import '../organization_host_pages.dart';
import '../page_explanation.dart';
import '../shell_services.dart';
import '../tokens.dart';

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
    required this.listOf,
    required this.goTo,
    required this.shellMounted,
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

  /// The list a project's open page belongs to, or was opened from where the project is gone.
  final ShellPlace Function(Machine machine, ProjectOnScreen? project) listOf;

  /// Goes to a place of the window.
  final void Function(ShellPlace place) goTo;

  /// Whether the frame still stands, for what runs after a frame.
  final bool Function() shellMounted;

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
    final openProject = services.shell.itemProject;
    final projectName = openProject ?? fleet?.selectedProject?.name;
    final found = projectsOnMachine(
      services.machines,
      machine,
    ).where((project) => project.name == projectName).firstOrNull;
    // Work may still name a project its machine does not list.
    final project = found == null || found.listed || found.name == defaultProject ? found : null;
    // A machine watched anew has given no list yet, which is no word that the project went.
    if (project == null && (openProject != null || found != null) && services.machines.all.contains(machine)) {
      final watched = services.machines.watching(machine);
      if (watched == null || !watched.listRead || watched.projectsReadAt == null) {
        return _notReadYet(machine, watched, projectName!);
      }
    }
    // A project's page whose project went - removed, cleared - goes back to the list it was opened from rather than
    // showing its machine's page under the project's name.
    if (project == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (shellMounted() && services.shell.section == Section.project && services.shell.itemProject == openProject) {
          goTo(listOf(machine, null));
        }
      });
      return const SizedBox.shrink();
    }
    final commands = pageProjectCommands(machine, project);
    final list = listOf(machine, project);
    final from = list.section == Section.machine ? list : null;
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

  /// The page of [name] while [machine] has not said yet whether it still holds it.
  Widget _notReadYet(Machine machine, FleetModel? watched, String name) {
    final list = listOf(machine, null);
    return ListView(
      key: ValueKey('project-not-read-yet ${machine.name}/$name'),
      padding: const EdgeInsets.all(Space.normal),
      children: [
        PageHead(
          title: name,
          titleInAppBar: false,
          path: [
            (
              label: list.section == Section.projects ? Section.projects.label : 'Projects on ${machine.name}',
              go: () => goTo(list),
            ),
          ],
        ),
        if (watched == null || watched.reachability == Reachability.connecting || watched.opening)
          Text('${machine.name} is not answering yet: it is being opened. This page is read once it answers.')
        else
          MachineNotAnswering(
            machine: machine.name,
            fleet: watched,
            readAt: watched.projectsReadAt,
            onTryAgain: () => unawaited(watched.refresh()),
          ),
      ],
    );
  }
}
