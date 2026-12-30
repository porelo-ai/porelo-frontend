import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';

import '../app/central_release.dart';
import '../app/commands.dart';
import '../app/fleet_model.dart';
import '../app/host_progress.dart';
import '../app/machines.dart';
import '../app/organization_source.dart';
import '../app/project_getting.dart';
import '../app/project_here.dart';
import '../app/project_origin.dart';
import '../app/settings.dart';
import 'command_menu.dart';
import 'machine_not_answering.dart';
import 'machine_tree.dart' show CentralStanding, OnTheMachine;
import 'organization_dialogs.dart' show hostsAdministeredBy;
import 'organization_token_words.dart';
import 'page_explanation.dart';
import 'page_words.dart';
import 'project_part_row.dart';
import 'tokens.dart';

/// How a repository's main branch on a machine stands against [forge], in words: what [standing] does not say is said
/// as not known, never as the same.
String mainBranchWords(CentralStanding? standing, String forge) => switch (standing) {
  CentralStanding(state: 'ahead', :final commits?) =>
    'main has $commits approved ${commits == 1 ? 'commit that is' : 'commits that are'} not on $forge yet',
  CentralStanding(state: 'ahead') => 'main has approved commits that are not on $forge yet, how many is not known',
  CentralStanding(state: 'up-to-date') => 'main is the same as on $forge',
  CentralStanding(state: 'moved-on') => 'main on $forge has moved on',
  CentralStanding(state: 'no-central') || CentralStanding(state: 'cannot-say', why: 'local') => 'no central forge',
  _ => 'how main stands on $forge is not known',
};

/// How the copy of [repository] on a person's own computer stands against [forge], in words. Porelo copies a repository
/// there at the first start in it, and compares its main with the forge only on a machine an organization uses.
String copyWords(Repository repository, String forge) => switch (repository) {
  Repository(mirror: '') => 'not copied yet',
  Repository(behindReason: 'MEASURED', behind: 0) => 'copied, up to date with $forge',
  Repository(behindReason: 'MEASURED', behind: 1) => 'copied, 1 commit behind $forge',
  Repository(behindReason: 'MEASURED', :final behind) => 'copied, $behind commits behind $forge',
  Repository(:final behindWords) => 'copied; ${behindWords[0].toLowerCase()}${behindWords.substring(1)}',
};

/// How one project stands on one machine: which of its repositories are there, and where the others are.
class MachineProjectPage extends StatelessWidget {
  /// The page of [project] on [machine], as [here] and [onTheMachine] know it.
  const MachineProjectPage({
    required this.machine,
    required this.fleet,
    required this.project,
    required this.origin,
    required this.organization,
    required this.settings,
    required this.path,
    required this.commands,
    required this.onWhole,
    required this.onTryAgain,
    required this.here,
    required this.said,
    required this.waits,
    required this.notRead,
    required this.onTheMachine,
    required this.waitsWhy,
    required this.giveToken,
    required this.centralSaid,
    required this.inDefault,
    required this.onStartProject,
    required this.putHere,
    required this.repositoryMenu,
    this.readAgain,
    this.getRepository,
    this.requested = const {},
    this.readingAgain = false,
    this.notReadAgain,
    this.came,
    this.highlight,
    this.onShown,
    super.key,
  });

  /// The machine.
  final Machine machine;

  /// What watches it, or null while nothing does.
  final FleetModel? fleet;

  /// The project, as the machine lists it.
  final ProjectOnScreen project;

  /// Where the project belongs.
  final ProjectOrigin origin;

  /// The organization this computer reads, or null.
  final Organization? organization;

  /// Where the page's explanation is kept.
  final Settings settings;

  /// The way back, to the machine's projects.
  final List<LeafPathStep> path;

  /// The project's menu.
  final List<Command> commands;

  /// Opens the page of the whole project.
  final VoidCallback onWhole;

  /// Asks a machine that does not answer again.
  final VoidCallback onTryAgain;

  /// Which of its repositories are on the machine.
  final ProjectHere here;

  /// What the host itself said of the project, or null.
  final HostProjectProgress? said;

  /// What the machine waits for before it takes more of the project, or null.
  final String? waits;

  /// Why the host was not asked how it stands, or null.
  final String? notRead;

  /// What the machine holds of each repository, by name.
  final Map<String, OnTheMachine> onTheMachine;

  /// Why the machine asks for the token, or null.
  final String? waitsWhy;

  /// Gives the machine the token it waits for, or null where it waits for none.
  final Command? giveToken;

  /// What the last bringing of the project to its central forge said, or null.
  final CentralReleaseSaid? centralSaid;

  /// What Default holds, or null for any other project and while it is not read.
  final List<DefaultRepository>? inDefault;

  /// Starts work in the project.
  final VoidCallback onStartProject;

  /// Asks to put one repository on the machine, or null where it is not the one the organization names.
  final void Function(String repository)? putHere;

  /// The menu of one repository.
  final List<Command> Function(Repository repository, OnTheMachine? held) repositoryMenu;

  /// Has a person's own computer read the project anew from the organization, or null where that is not offered.
  final VoidCallback? readAgain;

  /// Gets a repository from its own row, remembering where a failure belongs.
  final void Function(String repository)? getRepository;

  /// The rows clicked for the last getting; empty when the whole project was asked for.
  final Set<String> requested;

  /// Whether it is reading it now.
  final bool readingAgain;

  /// Why it could not the last time, or null.
  final String? notReadAgain;

  /// What the last reading brought, or null.
  final String? came;

  /// The command the finder went to.
  final String? highlight;

  /// Called once the menu opened on [highlight].
  final VoidCallback? onShown;

  bool get _answering => fleet?.reachability == Reachability.connected;

  bool get _isDefault => origin == ProjectOrigin.standing;

  /// Whether no organization uses the machine, so nothing on it is compared with the central forge.
  bool get _aPersonsOwn => machine.hostCard == null;

  OrganizationView? get _view => origin == ProjectOrigin.organization ? organization?.view : null;

  String get _forge => switch (organizationForgeName(_view)) {
    'central forge' => 'the central forge',
    final name => name,
  };

  /// The open pull requests of [repository], or null where none is known: silence, never a word that there is none.
  String? _openPullRequests(String repository) {
    final open = [
      for (final each in fleet?.pullRequests.open ?? const <({Project project, HostPullRequest request, bool stale})>[])
        if (each.project.name == project.name && each.request.repository == repository) each,
    ];
    if (open.isEmpty) return null;
    // Beside a machine that does not answer every row is the last known one, and the page says so above.
    final old = _answering && open.any((each) => each.stale);
    return '${counted(open.length, 'open pull request', 'open pull requests')}${old ? ' when last read' : ''}';
  }

  Widget _onIt(Repository repository) {
    final name = repository.name;
    final held = onTheMachine[name];
    final from = inDefault?.where((each) => each.name == name).firstOrNull?.comesFromAndGoes ?? repository.upstream;
    return ProjectPartRow(
      key: Key('repository $name'),
      icon: Icons.book_outlined,
      title: name,
      subtitle: [
        if (_isDefault) ...[
          if (from.isNotEmpty) from,
          if (held?.central != null) mainBranchWords(held?.central, _forge),
          if (repository.behindReason.isNotEmpty) repository.behindWords,
        ] else if (held?.central == null && _aPersonsOwn)
          copyWords(repository, _forge)
        else
          mainBranchWords(held?.central, _forge),
        if (here.gone.contains(name)) 'no longer in the project',
        ?_openPullRequests(name),
      ].join(' · '),
      menu: CommandMenu(
        key: Key('repository-menu $name'),
        enabled: _answering,
        tooltip: 'What can be done with $name',
        commands: repositoryMenu(repository, held),
      ),
    );
  }

  Widget _notOnIt(BuildContext context, Repository repository) {
    final name = repository.name;
    final view = _view;
    final host = machine.hostCard?.name;
    final elsewhere = view == null ? null : machineOfRepository(view, project.name, name, but: host);
    // The organization put it here, and the machine has not taken it.
    final planned = view != null && elsewhere == null && machineOfRepository(view, project.name, name) != null;
    final row = said?.repositories.where((each) => each.repository == name).firstOrNull;
    final lastKnown = view?.stale ?? false ? ' as last known' : '';
    final words = switch (elsewhere) {
      _ when view == null => 'Where it is, is not known',
      final other? when here.asRead => 'On $other$lastKnown',
      final other? => 'On $other$lastKnown. A repository is on one machine at a time: take it off there first.',
      null when row?.state == 'no-central' => 'Not taken: it names no central address',
      null when planned => waits == null ? 'Not taken by ${machine.name} yet' : 'Not here yet: the machine $waits',
      null => 'On no machine yet${lastKnown.isEmpty ? '' : ',$lastKnown'}',
    };
    final offered =
        view != null &&
        putHere != null &&
        elsewhere == null &&
        !planned &&
        hostsAdministeredBy(view).any((each) => each.name == host);
    final busy = organization?.busy ?? false;
    return ProjectPartRow(
      key: Key('repository $name'),
      icon: Icons.book_outlined,
      title: name,
      subtitle: readingAgain ? 'Getting it…' : words,
      action: offered
          ? OutlinedButton(
              key: Key('project-put-here $name'),
              onPressed: _answering && !busy ? () => putHere!(name) : null,
              child: const Text('Put it here…'),
            )
          : null,
      menu: readAgain == null
          ? null
          : CommandMenu(
              key: Key('repository-menu $name'),
              enabled: _answering,
              tooltip: 'What can be done with $name',
              commands: [
                Command(
                  id: 'project.getHere/$name',
                  label: getOnThisMachine,
                  detail: here.away.length == 1 ? null : getsAllMissing,
                  group: 'Repositories',
                  home: Home.repositoryRow,
                  run: () => getRepository != null ? getRepository!(name) : readAgain!(),
                  unavailable: readingAgain ? 'It is on its way.' : null,
                ),
              ],
            ),
      below: [
        if (!readingAgain && requested.contains(name) && notReadAgain != null)
          Text(
            notReadAgain!,
            key: Key('repository-get-refused $name'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (offered && _answering && busy) const Text('Another change is still being asked for.'),
      ],
    );
  }

  Widget _whatThisIs(BuildContext context) {
    final theme = Theme.of(context);
    final whole = switch (origin) {
      ProjectOrigin.organization => 'The whole project in ${_view?.name}',
      ProjectOrigin.own => 'The whole project in My projects',
      _ => null,
    };
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: Space.tight,
      children: [
        Text(
          _isDefault
              ? 'Your repositories, worked on with Porelo’s own settings.'
              : 'How the project stands on this machine.',
          style: theme.textTheme.bodySmall,
        ),
        if (origin == ProjectOrigin.otherOrganization)
          Text('Of an organization this computer does not read.', style: theme.textTheme.bodySmall),
        if (whyOriginNotKnown(machine, project, organization) case final why?)
          Text("Not known whether it is an organization's, since $why.", style: theme.textTheme.bodySmall),
        if (whole != null)
          InkWell(
            key: const Key('project-general-page'),
            onTap: onWhole,
            child: Text(
              whole,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.w600,
                decoration: TextDecoration.underline,
              ),
            ),
          ),
      ],
    );
  }

  /// What the machine waits for, what holds it, and what the last bringing to central said.
  List<Widget> _notices(BuildContext context) {
    final theme = Theme.of(context);
    final small = theme.textTheme.bodySmall;
    // Why something stays unknown, said once and only where something does.
    final open =
        here.unknown.isNotEmpty || here.here.any((each) => _unknownAtCentral(onTheMachine[each.name]?.central));
    return [
      if (waits case final waits?) ...[
        Text('The machine $waits', key: const Key('project-waits'), style: small),
        if (waitsWhy case final why?) Text(why, key: const Key('project-waits-why'), style: small),
        if (giveToken case final token? when token.visible) ...[
          FilledButton.tonal(
            key: const Key('project-give-token'),
            onPressed: _answering && token.available ? token.run : null,
            child: Text(token.label),
          ),
          if (_answering && !token.available) Text(token.unavailable!, style: small),
        ],
      ],
      if (said?.state == 'held')
        Text('Held: ${said?.why ?? 'it has unpushed work'}', key: const Key('project-held'), style: small),
      if (centralSaid case final said?)
        Text(
          said.words,
          key: const Key('project-central-said'),
          style: said.refused ? small?.copyWith(color: theme.colorScheme.error) : small,
        ),
      if (_answering && open && !_isDefault)
        if (notRead case final why?) Text(why, key: const Key('project-machine-note'), style: small),
    ];
  }

  static bool _unknownAtCentral(CentralStanding? standing) =>
      !{'ahead', 'up-to-date', 'moved-on', 'no-central'}.contains(standing?.state);

  @override
  Widget build(BuildContext context) {
    final fleet = this.fleet;
    final start = commands.where((each) => each.id == 'work.start').firstOrNull;
    final total = here.total;
    final known = here.unknown.isEmpty && total != null;
    return ListView(
      key: ValueKey('project-details ${machine.name}/${project.name}'),
      padding: const EdgeInsets.all(Space.normal),
      children: [
        PageHead(
          title: '${project.label} on ${machine.name}',
          pathEnd: project.label,
          titleInAppBar: false,
          path: path,
          id: 'project',
          settings: settings,
          // Default's page keeps its button: nothing else on it says that work starts here.
          action: _isDefault
              ? FilledButton(
                  key: const Key('project-start-work'),
                  onPressed: _answering && (start?.available ?? false) ? onStartProject : null,
                  child: const Text('Start work…'),
                )
              : null,
          menu: CommandMenu(
            key: const Key('project-menu'),
            enabled: _answering,
            commands: commands,
            tooltip: 'What can be done with ${project.label} on ${machine.name}',
            highlight: highlight,
            onShown: onShown,
          ),
        ),
        PageExplanation(id: 'project', settings: settings, parts: pageWords['project']!),
        _whatThisIs(context),
        if (fleet == null)
          Text('${machine.name} is not read yet.', style: TextStyle(color: Theme.of(context).colorScheme.error))
        else if (!_answering) ...[
          const SizedBox(height: Space.normal),
          MachineNotAnswering(
            machine: machine.name,
            fleet: fleet,
            readAt: fleet.projectsReadAt,
            onTryAgain: onTryAgain,
          ),
        ],
        for (final notice in _notices(context))
          Padding(
            padding: const EdgeInsets.only(top: Space.small),
            child: Align(alignment: AlignmentDirectional.centerStart, child: notice),
          ),
        if (came case final words?)
          Padding(
            padding: const EdgeInsets.only(top: Space.small),
            child: Text(words, key: const Key('project-came')),
          ),
        // Else its place is beside the missing ones.
        if (notReadAgain case final why? when here.away.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: Space.small),
            child: Text(
              why,
              key: const Key('project-not-read-again'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        const SizedBox(height: Space.small),
        if (here.here.isNotEmpty || !_isDefault && here.unknown.isEmpty)
          ProjectPartsSection(
            key: const Key('project-repositories'),
            title: _isDefault
                ? 'Repositories (${here.here.length})'
                : known
                ? 'Repositories here (${here.count} of $total)'
                : here.asRead
                ? 'Repositories here (${here.count})'
                : 'Repositories here',
            rows: [for (final each in here.here) _onIt(each)],
            empty: known
                ? 'None of its repositories is on this machine.'
                : 'Which of its repositories are on this machine is not known.',
          ),
        if (here.unknown.isNotEmpty)
          ProjectPartsSection(
            key: const Key('project-repositories-unknown'),
            title: 'Not known whether on this machine (${here.unknown.length})',
            rows: [for (final each in here.unknown) _onIt(each)],
          ),
        if (here.away.isNotEmpty)
          ProjectPartsSection(
            key: const Key('project-repositories-not-here'),
            title: 'Not on this machine (${here.away.length})',
            action: readAgain == null
                ? null
                : OutlinedButton(
                    key: const Key('project-read-again'),
                    onPressed: _answering && !readingAgain ? readAgain : null,
                    child: Text(
                      readingAgain
                          ? 'Getting ${here.away.length == 1 ? 'it' : 'them'}…'
                          : getMissingOnThisMachine(here.away.length),
                    ),
                  ),
            notes: [
              if (here.asRead)
                const Text(
                  'This machine read the project before these were added. They come together: a project is read whole.',
                ),
              // Said once: in the row that asked for it, else here.
              if (notReadAgain case final why? when !here.away.any((each) => requested.contains(each.name)))
                Text(
                  why,
                  key: const Key('project-not-read-again'),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
            rows: [for (final each in here.away) _notOnIt(context, each)],
          ),
      ],
    );
  }
}
