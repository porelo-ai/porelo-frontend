import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';

import '../app/commands.dart';
import '../app/fleet_model.dart';
import '../app/machine_functions.dart';
import '../app/machines.dart';
import '../app/page_project.dart';
import '../app/settings.dart';
import '../app/shown_address.dart';
import '../app/start_work.dart';
import 'command_menu.dart';
import 'machine_not_answering.dart';
import 'machine_tree.dart';
import 'page_explanation.dart';
import 'page_words.dart';
import 'project_part_row.dart';
import 'tokens.dart';

/// What a person does in one repository of a project, by the repository's name.
typedef RepositoryActs = ({
  void Function(String repository) start,
  void Function(String repository) sync,
  void Function(String repository) backups,
  void Function(String repository) opens,
  void Function(String repository) reach,
});

/// A project of the person's own: its repositories, each with its address, on the one machine it lies on.
class OwnProjectPage extends StatelessWidget {
  /// The page of [project] on [machine], with [commands] its menu.
  const OwnProjectPage({
    required this.machine,
    required this.machines,
    required this.project,
    required this.commands,
    required this.settings,
    required this.onBack,
    required this.acts,
    required this.onTryAgain,
    this.highlight,
    this.onShown,
    super.key,
  });

  /// The name the page's explanation is kept under.
  static const explanationId = 'own-project';

  /// The machine the project lies on, whichever is selected.
  final Machine machine;

  /// The machines watched.
  final Machines machines;

  /// The project.
  final ProjectOnScreen project;

  /// The project's menu.
  final List<Command> commands;

  /// Where the page's explanation is kept.
  final Settings settings;

  /// Returns to My projects.
  final VoidCallback onBack;

  /// What is done in one repository.
  final RepositoryActs acts;

  /// Asks the machine, which does not answer, again.
  final void Function(FleetModel fleet) onTryAgain;

  /// The command the finder is revealing.
  final String? highlight;

  /// Reports that the finder's destination is visible.
  final VoidCallback? onShown;

  @override
  Widget build(BuildContext context) {
    final fleet = machines.all.contains(machine) ? machines.watching(machine) : null;
    return ListenableBuilder(listenable: Listenable.merge([fleet]), builder: (context, _) => _page(fleet));
  }

  Widget _page(FleetModel? fleet) {
    final answering = fleet?.reachability == Reachability.connected;
    final repositories = workRepositoriesOf(project.name, project.project.repositoryStates);
    return ListView(
      key: ValueKey('own-project ${machine.name}/${project.name}'),
      padding: const EdgeInsets.all(Space.normal),
      children: [
        PageHead(
          title: project.label,
          titleInAppBar: false,
          path: [(label: 'My projects', go: onBack)],
          subtitle: 'Your own project, in no organization · on ${machine.name}',
          id: explanationId,
          settings: settings,
          menu: CommandMenu(
            key: const Key('project-menu'),
            enabled: answering,
            tooltip: 'What can be done with ${project.label} on ${machine.name}',
            commands: [
              for (final each in commands)
                if (!leftOutOfTheOwnPage.contains(each.id)) each,
            ],
            highlight: highlight,
            onShown: onShown,
          ),
        ),
        if (!answering && fleet != null)
          MachineNotAnswering(
            machine: machine.name,
            fleet: fleet,
            readAt: fleet.projectsReadAt,
            onTryAgain: () => onTryAgain(fleet),
          ),
        PageExplanation(id: explanationId, settings: settings, parts: pageWords[explanationId]!),
        ProjectPartsSection(
          // Without a list the machine has not said how many there are: never none.
          title: repositories.isEmpty ? 'Repositories' : 'Repositories (${repositories.length})',
          empty: '${machine.name} does not say which repositories it has.',
          rows: [for (final each in repositories) _repository(each, fleet, answering: answering)],
        ),
      ],
    );
  }

  Widget _repository(Repository repository, FleetModel? fleet, {required bool answering}) {
    final name = repository.name;
    final start = repositoryStartCommand(
      repository: name,
      onStart: project.canStartWork ? acts.start : null,
      unavailable: StartWork.whyNot(project.project) ?? notAnswering(fleet),
      carriedHere: repository.carriedHere,
    );
    final starts = answering && start.available && [start].servedBy(fleet).isNotEmpty;
    return ProjectPartRow(
      key: ValueKey('repository $name'),
      icon: Icons.book_outlined,
      title: name,
      subtitle: shownRepositoryAddress(repository.upstream) ?? '${machine.name} does not give its address',
      onTap: starts ? start.run : null,
      menu: CommandMenu(
        key: ValueKey('repository-menu $name'),
        enabled: answering,
        tooltip: 'What can be done with $name',
        commands: _commandsOf(repository, start).servedBy(fleet),
      ),
    );
  }

  List<Command> _commandsOf(Repository repository, Command start) {
    final name = repository.name;
    final noFile = project.canBeActedOn
        ? null
        : project.canStartWork
        ? '${project.name} has no project file on this machine.'
        : 'This repository is not on this machine.';
    Command repositoryCommand({
      required String id,
      required String label,
      required void Function(String repository) run,
      required String? unavailable,
    }) => Command(
      id: id,
      label: label,
      group: 'Repositories',
      home: Home.repositoryRow,
      run: () => run(name),
      unavailable: unavailable,
    );
    return [
      start,
      repositoryCommand(
        id: 'sync $name',
        label: "Ask $name's upstream how far behind it is, now",
        run: acts.sync,
        unavailable: noFile,
      ),
      repositoryCommand(id: 'backups $name', label: 'Backups of $name', run: acts.backups, unavailable: noFile),
      repositoryCommand(
        id: 'opens $name',
        label: 'Show what work in $name would open, creating nothing',
        run: acts.opens,
        unavailable: project.canStartWork ? null : noFile,
      ),
      repositoryCommand(
        id: 'reach $name',
        label: 'What $name may reach, on top of what the project grants',
        run: acts.reach,
        unavailable: noFile,
      ),
      if (repository.limits case final limits?)
        repositoryCommand(
          id: 'limits $name',
          label: 'Its limits: ${limits.words}',
          run: (_) {},
          unavailable: 'Limits are set in the project repository.',
        ),
    ];
  }
}

/// A repository's [address] in short, without any secret in it, or null where there is none.
String? shownRepositoryAddress(String address) => address.isEmpty ? null : addressInShort(address);
