import 'package:material_ui/material_ui.dart';

import '../app/fleet_model.dart';
import '../app/machines.dart';
import '../app/commands.dart';
import '../app/organization_source.dart';
import '../app/project_origin.dart';
import 'command_menu.dart';
import 'filtered_list_section.dart';
import 'machine_tree.dart';
import 'project_part_row.dart';
import 'tokens.dart';
import 'page_explanation.dart';

/// Whether the number of the person's own projects is known: a machine gave its list, or there is none to give one.
bool ownProjectsRead(Machines machines) {
  final notShown = {for (final each in machinesNotShown(machines)) each.machine};
  return notShown.isEmpty ||
      listedMachines(machines).any((machine) => !notShown.contains(machine) && !machines.lacksPorelo(machine));
}

/// How many projects of the person's own the machines connected now hold; null where that is not known, as while the
/// organization that may have them was not read.
int? ownProjectCount(Machines machines, Organization? organization) {
  if (!ownProjectsRead(machines)) return null;
  final count = ownProjects(machines, organization).length;
  return count == 0 && projectsNotKnown(machines, organization).isNotEmpty ? null : count;
}

/// The person's own projects, in no organization, each on its one machine, and the machines whose own are not shown.
class ProjectsPage extends StatelessWidget {
  /// Creates the list without merging equal project names across machines.
  const ProjectsPage({
    required this.machines,
    required this.organization,
    required this.onProject,
    required this.menuFor,
    super.key,
  });

  /// The watched machines and their daemon state.
  final Machines machines;

  /// The organization this computer reads, whose projects are not the person's own; null where there is none.
  final Organization? organization;

  /// Opens a project on its exact machine.
  final void Function(Machine machine, String project) onProject;

  /// Creates commands for one project on one machine.
  final List<Command> Function(Machine machine, ProjectOnScreen project) menuFor;

  @override
  Widget build(BuildContext context) {
    final rows = ownProjects(machines, organization);
    final notKnown = projectsNotKnown(machines, organization);
    final notShown = machinesNotShown(machines);
    final read = ownProjectCount(machines, organization) != null;
    return ListView(
      key: const Key('projects-page'),
      padding: const EdgeInsets.all(Space.normal),
      children: [
        FilteredListSection(
          storageId: 'projects',
          leaf: true,
          collapsible: false,
          titleInAppBar: true,
          read: read,
          title: 'My projects',
          searchHint: 'Filter projects',
          subtitle: read
              ? '${counted(rows.length, 'project', 'projects')} of your own, in no organization'
              : 'not read',
          // With a machine left out, an empty list says nothing about that one.
          emptyWords: notShown.isEmpty && notKnown.isEmpty
              ? organization == null
                    ? null
                    : 'No projects outside your organization.'
              : 'No project of your own on the machines connected now.',
          rows: [
            for (final (:machine, :project) in rows)
              (words: '${project.label} ${machine.name}', child: _row(machine, project)),
          ],
          afterRows: [
            for (final (:machine, :project, :why) in notKnown)
              _NotShown(
                "${project.label} on ${machine.name}: not known whether it is an organization's, since $why.",
                key: ValueKey('projects-not-known ${machine.name}/${project.name}'),
              ),
            for (final (:machine, :reading) in notShown)
              _NotShown(
                reading
                    ? '${machine.name} is still being read.'
                    : '${machine.name} is not connected. Projects of your own there are not shown.',
                key: ValueKey('projects-not-shown ${machine.name}'),
              ),
          ],
        ),
      ],
    );
  }

  Widget _row(Machine machine, ProjectOnScreen project) {
    final identity = '${machine.name}/${project.name}';
    final repositories = workRepositoriesOf(project.name, project.project.repositoryStates).length;
    void open() => onProject(machine, project.name);
    return KeyedSubtree(
      key: ValueKey('projects-row $identity'),
      child: ProjectPartRow(
        key: ValueKey('project $identity'),
        icon: Icons.folder_outlined,
        title: project.label,
        // No list is not no repository: the machine has not said.
        subtitle:
            '${repositories == 0 ? 'repositories not known' : counted(repositories, 'repository', 'repositories')}'
            ' · on ${machine.name}',
        onTap: open,
        menu: CommandMenu(
          key: ValueKey('projects-menu $identity'),
          commands: [
            listOpenCommand(label: 'Open the project', home: Home.projectRow, open: open),
            ...menuFor(machine, project),
          ],
          tooltip: 'What can be done with ${project.label} on ${machine.name}',
        ),
      ),
    );
  }
}

/// Why a project, or those of a machine, are missing from the list.
class _NotShown extends StatelessWidget {
  const _NotShown(this.words, {super.key});

  final String words;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: Space.wide),
      child: Material(
        color: colors.surfaceContainer,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: colors.outlineVariant, width: Space.hairline),
          borderRadius: BorderRadius.circular(Radii.medium),
        ),
        child: Padding(padding: const EdgeInsets.all(Space.normal), child: Text(words)),
      ),
    );
  }
}
