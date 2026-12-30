import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart' show defaultProject;

import '../app/commands.dart';
import '../app/fleet_model.dart';
import '../app/host_progress.dart';
import '../app/machines.dart';
import '../app/organization_source.dart';
import '../app/project_here.dart';
import '../app/project_origin.dart';
import 'command_menu.dart';
import 'filtered_list_section.dart';
import 'machine_view.dart' show Highlight;
import 'page_explanation.dart';
import 'project_part_row.dart';
import 'tokens.dart';
import 'window_size.dart';

/// What of a project of this [origin] is on the machine, as [here] knows it: never a count of what the
/// machine does not say. [organization] is the name of the one this computer reads.
String projectHereWords(ProjectOrigin origin, ProjectHere here, {String? organization}) {
  if (origin == ProjectOrigin.standing) return 'Always there, for work in no project';
  final whose = switch (origin) {
    ProjectOrigin.own => 'Your own, in no organization',
    ProjectOrigin.otherOrganization => 'Of an organization this computer does not read',
    ProjectOrigin.notKnown => "Not known whether it is an organization's",
    ProjectOrigin.organization when organization != null => 'Of $organization',
    _ => null,
  };
  final names = here.here.map((each) => each.name).join(', ');
  final unknown = here.unknown.map((each) => each.name).join(', ');
  final words = switch ((here.count, here.total)) {
    (final count, null) when here.asRead => '${counted(count, 'repository', 'repositories')}: $names',
    _ when here.here.isEmpty && (here.total == null || unknown.isNotEmpty) =>
      'which repositories are here is not known',
    (_, null) => 'here: $names; how many repositories it has is not known',
    _ when unknown.isNotEmpty => 'here: $names; not known of $unknown',
    (0, 1) => 'its only repository is not here: ${here.away.single.name}',
    (0, final total) => 'none of its $total repositories is here',
    (1, 1) => 'its only repository: $names',
    (final count, final total) when count == total => '$total repositories: $names',
    (final count, final total) => '$count of its $total repositories: $names',
  };
  return whose == null ? '${words[0].toUpperCase()}${words.substring(1)}' : '$whose · $words';
}

/// The rows of the projects [machine] itself lists, from its last answer: the organization's, those of another one, the
/// not known to be one's, the person's own, and Default last, each with its name. [heard] is the host's own word on a project. [takeOff] takes something of a project off the machine, after
/// everything else its menu offers.
List<({String name, Widget row})> machineProjectRows({
  required Machine machine,
  required Machines machines,
  required Organization? organization,
  required void Function(String project) onProject,
  required List<Command> Function(ProjectOnScreen project) projectCommands,
  HostProjectProgress? Function(ProjectOnScreen project)? heard,
  String? Function(ProjectOnScreen project)? waits,
  List<Command> Function(ProjectOnScreen project)? takeOff,
}) {
  final view = organization?.view;
  const order = [
    ProjectOrigin.organization,
    ProjectOrigin.otherOrganization,
    ProjectOrigin.notKnown,
    ProjectOrigin.own,
    ProjectOrigin.standing,
  ];
  final listed = [
    for (final project in projectsOnMachine(machines, machine))
      // One that only a task names is none the machine carries.
      if (project.listed || project.name == defaultProject)
        (project: project, origin: projectOrigin(machine, project, organization)),
  ];
  return [
    for (final origin in order)
      for (final each
          in listed.where((each) => each.origin == origin).toList()
            ..sort((a, b) => a.project.label.toLowerCase().compareTo(b.project.label.toLowerCase())))
        (
          name: each.project.label,
          row: _row(
            machine: machine,
            project: each.project,
            origin: origin,
            view: view,
            onOpen: () => onProject(each.project.name),
            commands: [...projectCommands(each.project), ...?takeOff?.call(each.project)],
            said: heard?.call(each.project),
            waits: waits?.call(each.project),
            now: organization?.addressOf(each.project.name, ask: false)?.repositories,
          ),
        ),
  ];
}

Widget _row({
  required Machine machine,
  required ProjectOnScreen project,
  required ProjectOrigin origin,
  required OrganizationView? view,
  required VoidCallback onOpen,
  required List<Command> commands,
  required HostProjectProgress? said,
  required String? waits,
  required List<String>? now,
}) {
  final standing = origin == ProjectOrigin.standing;
  final identity = '${machine.name}/${project.name}';
  return ProjectPartRow(
    key: ValueKey('project $identity'),
    icon: Icons.folder_outlined,
    title: project.label,
    subtitle: projectHereWords(
      origin,
      projectHere(
        machine: machine,
        project: project,
        origin: origin,
        view: view,
        said: said,
        waits: waits != null,
        now: now,
      ),
      organization: view?.name,
    ),
    below: [if (waits != null) Text('The machine $waits')],
    onTap: onOpen,
    menu: CommandMenu(
      key: ValueKey('projects-menu $identity'),
      tooltip: 'What can be done with ${project.label} on ${machine.name}',
      commands: [
        listOpenCommand(label: standing ? 'Open' : 'Open the project', home: Home.projectRow, open: onOpen),
        ...standing ? commands.where((command) => command.id == 'work.start') : commands,
      ],
    ),
  );
}

/// What one machine carries: its projects, each with what of it is there, and what puts another one on it.
class MachineProjectsList extends StatelessWidget {
  /// The list of [rows] on [machine] under [head], with [put] what puts a project on it, null where this person puts
  /// none there; [read] says whether the machine has said its projects.
  const MachineProjectsList({
    required this.machine,
    required this.rows,
    required this.head,
    required this.read,
    required this.put,
    this.highlight,
    super.key,
  });

  /// The machine.
  final Machine machine;

  /// Its projects.
  final List<({String name, Widget row})> rows;

  /// Where the page sits, what is said above its rows, and whether these are the last known ones.
  final LeafHead head;

  /// Whether the machine has answered with its projects.
  final bool read;

  /// Puts a project of the organization on the machine.
  final Command? put;

  /// The command the finder went to.
  final String? highlight;

  @override
  Widget build(BuildContext context) {
    final standing = rows.any((row) => row.name == 'Default') ? ' and Default' : '';
    final projects = rows.length - (standing.isEmpty ? 0 : 1);
    final target = WindowSize.fromContext(context).showsTwoPanes ? Sizes.leafSort : Sizes.touchTarget;
    return ListView(
      padding: const EdgeInsets.all(Space.normal),
      children: [
        FilteredListSection(
          key: ValueKey('machine-projects ${machine.name}'),
          storageId: 'machine-projects ${machine.name}',
          leaf: true,
          collapsible: false,
          titleInAppBar: true,
          title: 'Projects',
          actionAtEdge: true,
          path: head.path,
          pathKey: head.pathKey,
          read: read,
          subtitle:
              '${machine.hostCard == null ? 'On ${machine.name}' : 'What ${machine.name} carries'}: '
              '${counted(projects, 'project', 'projects')}$standing',
          search: head.filter,
          staleRows: head.stale,
          beforeRows: head.notices,
          actions: [
            if (put case final command? when command.visible)
              Highlight(
                active: highlight == command.id,
                child: FilledButton(
                  key: Key(command.id),
                  style: FilledButton.styleFrom(minimumSize: Size(target, target)),
                  onPressed: command.available ? command.run : null,
                  child: Text(command.label),
                ),
              ),
          ],
          drawnCommands: [?put],
          // The order given is the page's own.
          sorts: [SectionSort('Default last', (row) => '$row'.padLeft(6, '0'))],
          rows: [for (final row in rows) (words: row.name, child: row.row)],
        ),
      ],
    );
  }
}
