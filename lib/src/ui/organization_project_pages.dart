import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app/commands.dart';
import '../app/organization_source.dart';
import '../app/repository_address.dart';
import '../app/run_here.dart' show WorkspaceRefused;
import '../app/run_porelo.dart' show asSentence;
import '../app/project_getting.dart';
import '../app/project_here.dart' show machineOfRepository;
import '../app/project_origin.dart' show thisMachineWords;
import '../app/settings.dart';
import '../app/shown_address.dart' show addressInShort;
import 'field_column.dart';
import 'command_menu.dart';
import 'page_explanation.dart';
import 'project_part_row.dart';
import 'organization_dialogs.dart';
import 'organization_token_words.dart';
import 'placing_project_dialog.dart' show GiveHostToken;
import 'tokens.dart';
import 'expandable_list_row.dart';

/// What is true of a repository's name, as for any folder it becomes.
final _repositoryName = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]*$');

/// The person's role in [project] as the organization's lists say it, in the words its page says it: from the
/// organization's read and what `project list` answered as [listed]. Null for a member whose role it has not said.
///
/// A Project Admin is one the organization's read names so: `project list` may have answered before it changed.
String? _listedRole(OrganizationView view, OrganizationProject project, ListedProject? listed) {
  if (!project.admins.contains(view.me) && !project.members.contains(view.me)) return 'not a member';
  if (!view.holdsRoles) return 'no role';
  if (listed?.locked ?? false) return 'locked';
  if (project.admins.contains(view.me)) return 'Project Admin';
  return listed?.role == ProjectView.adminRole ? null : listed?.role;
}

class _Problem extends StatelessWidget {
  const _Problem(this.words, {required this.onRetry});

  final String words;

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: Space.small),
    child: Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: Space.normal,
      children: [
        Text(words, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        TextButton(
          key: const Key('organization-project-read-again'),
          onPressed: onRetry,
          child: const Text('Try again'),
        ),
      ],
    ),
  );
}

/// One project: its repositories and its members with their role. Its project admins change them here; a member reads
/// the same page and changes nothing. Work on it starts from its row under My projects, which names its host.
class OrganizationProjectPage extends StatefulWidget {
  /// Reads [project] from [organization].
  const OrganizationProjectPage({
    required this.organization,
    required this.project,
    required this.onBack,
    this.path = const [],
    this.machinesOf,
    this.getHere,
    this.getMissing,
    this.onStartHere,
    this.connections,
    this.onGiveToken,
    this.settings,
    this.explanation = const [],
    super.key,
  });

  /// Where the page's explanation is kept, or null for a page that draws none.
  final Settings? settings;

  /// What the page is and what a person does there, under its `i`.
  final List<({String title, String words})> explanation;

  /// The ancestors of the place this project was opened from.
  final List<LeafPathStep> path;

  /// The organization.
  final Organization organization;

  /// The machines a repository lies on, the person's own among them; absent, the one the organization names.
  final List<String> Function(String repository)? machinesOf;

  /// How the project comes to this computer; null where that is not offered.
  final GetProjectHere? getHere;

  /// How the repositories this computer lacks come to it; null where that is not offered.
  final GetProjectHere? getMissing;

  /// Starts work in a repository on this computer; null where it cannot from here.
  final void Function(String repository)? onStartHere;

  /// How this computer reaches the machines, to follow one the project was just put on; null where it cannot.
  final HostConnections? connections;

  /// Gives a machine waiting for one this person's token; null where it cannot be given from here.
  final GiveHostToken? onGiveToken;

  /// The project's name.
  final String project;

  /// Returns to the list.
  final VoidCallback onBack;

  /// The name the page's explanation is kept under.
  static const explanationId = 'organization-project';

  @override
  State<OrganizationProjectPage> createState() => _OrganizationProjectPageState();
}

class _OrganizationProjectPageState extends State<OrganizationProjectPage> {
  ProjectView? _view;
  String? _problem;
  bool _reading = true;

  /// Whether [_view] is the session's last read, not yet confirmed by this page's own: a change would carry its
  /// revision, so none is offered.
  bool _lastRead = false;

  /// Whether [_view] is not confirmed as the project stands: the session's last read, or the state Porelo kept and has
  /// not checked. A change would carry its revision, so none is offered.
  bool get _unconfirmed => _lastRead || (_view?.stale ?? false);

  @override
  void initState() {
    super.initState();
    _bind();
  }

  @override
  void didUpdateWidget(OrganizationProjectPage old) {
    super.didUpdateWidget(old);
    if (old.organization == widget.organization && old.project == widget.project) return;
    _unbind(old.organization);
    // A read still under way is the project before.
    _reads++;
    _bind();
  }

  @override
  void dispose() {
    _unbind(widget.organization);
    super.dispose();
  }

  void _bind() {
    _view = widget.organization.lastReadOf(widget.project);
    _lastRead = _view != null;
    _problem = null;
    widget.organization.addListener(_organizationChanged);
    widget.organization.addWriteRead(_read);
    unawaited(_read());
  }

  void _unbind(Organization organization) {
    organization.removeListener(_organizationChanged);
    organization.removeWriteRead(_read);
  }

  int _reads = 0;
  void _organizationChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _read() async {
    if (!mounted) return;
    final read = ++_reads;
    final mark = widget.organization.writeMark;
    widget.organization.readingProjectAgain(widget.project);
    // First, as a project read answering before it waits for its members' cards; one under way is waited for.
    if (widget.organization.view == null && !widget.organization.reading) {
      unawaited(widget.organization.refresh());
    }
    setState(() {
      _reading = true;
      // Until this read lands, what the page shows is the project as last read.
      _lastRead = _view != null;
      _problem = null;
    });
    var taken = true;
    try {
      final view = await switch (widget.organization.source) {
        final ReadsKeptFirst keptFirst => keptFirst.readProjectKeptFirst(
          widget.project,
          (kept) => _showKept(read, kept),
        ),
        final source => source.readProject(widget.project),
      };
      // A read that answers after a later one was asked for may be the older.
      if (!mounted || read != _reads) return;
      // Begun before a change was answered, it may hold the project as it stood before: the change reads it again.
      if (!widget.organization.readsAfterWrites(mark)) {
        taken = false;
        return;
      }
      widget.organization.rememberProjectRevision(view);
      setState(() {
        _view = view;
        _lastRead = false;
        _problem = null;
      });
    } on OrganizationRefused catch (refused) {
      if (mounted && read == _reads) setState(() => _problem = refused.words);
    } on Exception {
      if (mounted && read == _reads) setState(() => _problem = 'The project could not be read.');
    } finally {
      if (mounted && read == _reads && taken) setState(() => _reading = false);
    }
  }

  /// Shows [kept], the state Porelo kept, while read [read] waits for its check, where nothing checked is shown: a
  /// last read that was checked stays until this read's check answers. Stale, nothing is changed from it.
  void _showKept(int read, ProjectView kept) {
    if (!mounted || read != _reads || !(_view?.stale ?? true)) return;
    // An unchecked answer with no names must not empty repositories already shown while the check still runs.
    if ((_view?.repositories.isNotEmpty ?? false) && kept.repositories.isEmpty) return;
    setState(() => _view = kept);
  }

  void _show(Widget dialog) => unawaited(
    showDialog<void>(
      context: context,
      builder: (_) => widget.organization.busy
          ? const AlertDialog(content: Text('Another change is still being asked for.'))
          : dialog,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final view = _view;
    final organization = widget.organization.view;
    final listed = organization?.projects.where((each) => each.name == widget.project).firstOrNull;
    final listedRole = organization == null || listed == null
        ? null
        : _listedRole(organization, listed, widget.organization.listedOf(widget.project));
    final isAdmin =
        view != null &&
        organization != null &&
        organization.holdsRoles &&
        view.members.any(
          (member) =>
              member.login == organization.me &&
              member.role == ProjectView.adminRole &&
              (member.standing == CardStanding.trusted || member.standing == CardStanding.notYet) &&
              !member.locked,
        ) &&
        // A last read claims no Project Admin the organization's list does not name.
        (!_unconfirmed || listedRole == 'Project Admin');
    final readRole = view == null || organization == null ? null : _myRole(view, organization);
    final busy = widget.organization.busy ? 'Another change is still being asked for.' : null;
    // Before it is opened there is no project.yml to change: opening it is all there is to do.
    final changes = isAdmin && view.opened && !_unconfirmed;
    final commands = [
      if (view != null && view.opened && !changes) _reviewSaid(view.review),
      if (changes) ...[
        for (final policy in ['required', 'optional'])
          if (view.review != policy) _reviewCommand(view, policy),
        organizationCommand(
          id: 'changeAddress',
          label: 'Change the address of its own repository…',
          unavailable: busy,
          run: () => _show(_AddressDialog(widget.organization, view)),
        ),
      ],
      // A last read not yet confirmed offers no change, a machine's neither.
      if (!_unconfirmed) ..._machineCommands(organization),
    ];
    return ListView(
      key: ValueKey('organization-project ${widget.project}'),
      padding: const EdgeInsets.all(Space.normal),
      children: [
        PageHead(
          title: widget.project,
          titleInAppBar: false,
          path: widget.path,
          pathKeys: const {'Projects': Key('organization-project-back')},
          subtitle: 'What belongs to the project and who works in it.',
          // A last read's role may have changed since: the head says the list's, or none where it has not said it.
          beside: [
            if ((_unconfirmed || readRole == null ? listedRole : readRole) case final role?)
              Flexible(child: StateChip(_roleWords(role))),
          ],
          action: switch (widget.getHere) {
            final here? when view != null && view.opened => OutlinedButton(
              key: const Key('project-get-here'),
              onPressed: here.busy || here.whyNot != null ? null : here.get,
              child: Text(here.busy ? 'Getting it…' : getOnThisMachine),
            ),
            _ => null,
          },
          menu: commands.isEmpty
              ? null
              : CommandMenu(tooltip: 'What can be done with ${widget.project}', commands: commands),
          id: widget.settings == null ? null : OrganizationProjectPage.explanationId,
          settings: widget.settings,
        ),
        if (widget.settings case final settings? when widget.explanation.isNotEmpty)
          PageExplanation(id: OrganizationProjectPage.explanationId, settings: settings, parts: widget.explanation),
        if (widget.getHere?.whyNot case final why? when view != null && view.opened)
          Text(why, key: const Key('project-get-here-why')),
        if (widget.getMissing case final here? when view != null && view.opened) ...[
          if (here.came case final words?) Text(words, key: const Key('project-came')),
          if (here.refused case final why? when !_saidInItsRow(here, view, organization))
            Text(
              why,
              key: const Key('project-get-here-refused'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
        if (_problem case final problem?) _Problem(problem, onRetry: () => unawaited(_read())),
        if (_reading && _lastRead)
          Text('Reading ${widget.project} again…', key: const Key('organization-project-reading-again'))
        else if (_reading)
          Text('Reading ${widget.project}: its address, repositories, and members…'),
        if (_lastRead && !_reading)
          Text(
            'This is ${widget.project} as last read; it could not be read again.',
            key: const Key('organization-project-as-last-read'),
          ),
        if (view != null && view.stale)
          Text(
            [
              'This is ${widget.project} as Porelo kept it, not as checked just now; it may have moved on.',
              lastChecked(view.checkedAt),
              if (!_reading && view.staleWhy != null) 'Why: ${view.staleWhy!.words}',
            ].join(' '),
            key: const Key('organization-project-kept'),
          ),
        OrganizationChangeMark(widget.organization),
        for (final change in widget.organization.rowChanges)
          // Putting it on a machine or taking it off is asked from here too: its refusal stands here.
          if (change.input['project'] == widget.project &&
              (view == null ||
                  change.change == OrganizationChange.createProjectRepository ||
                  change.change == OrganizationChange.addProjectToHost ||
                  change.change == OrganizationChange.removeProjectFromHost))
            OrganizationPendingRow(
              widget.organization,
              change,
              onReview: () => unawaited(_read()),
              unconfirmed: _unconfirmed,
            ),
        if (view != null && !view.opened) _notOpened(view),
        if (view != null && view.opened) ...[
          _repositories(view, organization, changes),
          _members(view, organization, changes),
        ],
      ],
    );
  }

  /// [role] as the head says it of the person reading.
  static String _roleWords(String role) => switch (role) {
    'Project Admin' => 'you are its admin',
    'not a member' => 'you are not a member',
    'no role' => 'your card holds no role',
    'locked' => 'you are locked',
    'developer' => 'you are a member',
    _ => role,
  };

  /// Putting the project on a machine and taking it off, as its row on the Organization page offers them: to whoever
  /// administers a machine to put it on, or the one carrying it.
  List<Command> _machineCommands(OrganizationView? organization) {
    final project = organization?.projects.where((each) => each.name == widget.project).firstOrNull;
    if (organization == null || project == null) return const [];
    final hosts = hostsAdministeredBy(organization);
    final carrying = [
      for (final host in hosts)
        if (host.name == project.host || host.projects.contains(project.name)) host.name,
    ];
    // Its placing waiting for the token on a machine of this person's is followed again from here, as it was put on.
    final waits = projectWaits(organization, widget.connections, project.name);
    return [
      if ((!organization.carriedWhole(project.name) ||
              waits.any((wait) => hosts.any((host) => host.name == wait.host))) &&
          hosts.isNotEmpty)
        Command(
          id: 'project.putOnMachine',
          label: 'Put it on a machine…',
          group: 'Organization',
          home: Home.organizationRow,
          unavailable: widget.organization.busy ? 'Another change is still being asked for.' : null,
          run: () => unawaited(
            putProjectOnAMachine(
              context,
              organization: widget.organization,
              project: widget.project,
              connections: widget.connections,
              onGiveToken: widget.onGiveToken,
            ),
          ),
        ),
      // A project divided among machines names no single one, and each of this person's gives up its own part.
      for (final machine in carrying)
        Command(
          id: carrying.length == 1 ? 'project.takeOffMachine' : 'project.takeOffMachine/$machine',
          label: carrying.length == 1 ? 'Take it off the machine…' : 'Take it off $machine…',
          group: 'Organization',
          home: Home.organizationRow,
          unavailable: widget.organization.busy ? 'Another change is still being asked for.' : null,
          danger: true,
          run: () => _show(takeProjectOffTheMachine(widget.organization, project: widget.project, machine: machine)),
        ),
    ];
  }

  /// The review policy as it stands, for a reader who is offered no change of it.
  Command _reviewSaid(String? review, {String? repository}) => organizationCommand(
    id: repository == null ? 'projectReviewSaid' : 'repositoryReviewSaid/$repository',
    label: switch (review) {
      'required' => 'Review is required',
      'optional' => 'Review is optional',
      _ => 'Review: not known',
    },
    unavailable: switch (review) {
      'required' => 'Work must be reviewed before it leaves the gate.',
      'optional' => 'Work may leave the gate without a review.',
      null => 'Porelo does not name the review policy, so this page cannot say whether review is required.',
      final word => 'Porelo calls the review policy “$word”; this page cannot say whether review is required.',
    },
    run: () {},
  );

  Command _reviewCommand(ProjectView view, String policy, {String? repository}) {
    final target = repository == null ? view.name : '$repository in ${view.name}';
    return organizationCommand(
      id: repository == null ? 'projectReview/$policy' : 'repositoryReview/$repository/$policy',
      label: policy == 'required' ? 'Require review…' : 'Make review optional…',
      unavailable: widget.organization.busy ? 'Another change is still being asked for.' : null,
      run: () => _show(
        OrganizationConfirmDialog(
          widget.organization,
          title: policy == 'required' ? 'Require review in $target?' : 'Make review optional in $target?',
          words: policy == 'required'
              ? 'Work must be reviewed before it leaves the gate. $_byHandWords'
              : 'Work may leave the gate without a review. $_byHandWords',
          confirm: _showTheEntry,
          change: OrganizationChange.changeProjectReview,
          input: {'project': view.name, 'repository': ?repository, 'review': policy},
        ),
      ),
    );
  }

  /// A page reached with an old link or a stale list: its repository is made on the Organization page.
  Widget _notOpened(ProjectView view) => Padding(
    padding: const EdgeInsets.only(bottom: Space.normal),
    child: Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: Space.normal,
      runSpacing: Space.small,
      children: [
        Text(
          '${view.name} has no Git repository yet. '
          'It waits for ${view.admins.isEmpty ? 'its Project Admin' : view.admins.join(' or ')}, on the Organization page.',
        ),
        OutlinedButton(
          key: const ValueKey('organization.backFromProject'),
          onPressed: widget.onBack,
          child: const Text('Go back'),
        ),
      ],
    ),
  );

  String _myRole(ProjectView view, OrganizationView organization) {
    final me = view.members.where((member) => member.login == organization.me).firstOrNull;
    if (me == null) return 'not a member';
    if (!organization.holdsRoles || me.standing == CardStanding.revoked || me.standing == CardStanding.refused) {
      return 'no role';
    }
    if (me.locked) return 'locked';
    return me.role == ProjectView.adminRole ? 'Project Admin' : me.role;
  }

  Widget _repositories(ProjectView view, OrganizationView? organization, bool isAdmin) {
    final problem = switch (view.repositoriesCause) {
      final cause? when !view.stale =>
        '${asSentence(repositoriesCauseWords(cause, organizationForgeName(organization)))}.',
      _ => view.repositoriesProblem,
    };
    return ProjectPartsSection(
      // A list that was not read has no number.
      title: problem == null ? 'Repositories (${view.repositories.length})' : 'Repositories',
      notes: [
        if (problem != null)
          if (_reading)
            const Text('Reading the repositories…')
          else
            _Problem(problem, onRetry: () => unawaited(_read())),
      ],
      empty: problem == null ? 'No repositories yet.' : null,
      action: isAdmin
          ? OutlinedButton(
              key: const ValueKey('organization.addRepository'),
              onPressed: widget.organization.busy ? null : () => _show(_AddRepositoryDialog(widget.organization, view)),
              child: const Text('Add a repository'),
            )
          : null,
      rows: rowsWithOrganizationChanges(
        widget.organization,
        scope: 'project-repositories ${view.name}',
        onReview: () => unawaited(_read()),
        rows: [
          for (final repository in view.repositories)
            (name: repository.name, row: _repository(view, organization, repository, isAdmin)),
        ],
      ),
    );
  }

  List<String> _machinesOf(ProjectView view, OrganizationView? organization, String repository) =>
      widget.machinesOf?.call(repository) ?? [?organization?.machineOf(view.name, repository)];

  /// Whether a refused getting stands in the row that asked for it, so it is not said twice.
  bool _saidInItsRow(GetProjectHere here, ProjectView view, OrganizationView? organization) => view.repositories.any(
    (each) =>
        here.requested.contains(each.name) && !_machinesOf(view, organization, each.name).contains(thisMachineWords),
  );

  Widget _repository(ProjectView view, OrganizationView? organization, ProjectRepository repository, bool isAdmin) {
    final machines = _machinesOf(view, organization, repository.name);
    final missing = !machines.contains(thisMachineWords);
    final getting = widget.getMissing;
    final refused = missing && (getting?.requested.contains(repository.name) ?? false) ? getting?.refused : null;
    return ProjectPartRow(
      key: ValueKey('repository ${repository.name}'),
      icon: Icons.book_outlined,
      title: repository.name,
      subtitle: switch (repository.address) {
        final address? when address.isNotEmpty => addressInShort(address),
        _ => 'no address named',
      },
      chip: missing && (getting?.busy ?? false)
          ? 'Getting it…'
          : organization == null
          ? null
          : machines.isEmpty
          ? 'on no machine yet'
          : 'on ${machines.join(' and ')}',
      tone: machines.isEmpty ? 'waiting' : null,
      below: [
        if (refused != null)
          Text(
            refused,
            key: ValueKey('repository-get-refused ${repository.name}'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (repository.namesNoCentral)
          Text(
            'It names no central address, so a machine takes nothing from it. '
            '${(repository.address ?? '').isEmpty
                ? 'It names no address to take either, so it has to be removed and added again.'
                : isAdmin
                ? 'Name one from its menu.'
                : 'Its Project Admin can name one.'}',
          ),
      ],
      menu: CommandMenu(
        commands: [
          if (widget.onStartHere != null && machines.contains(thisMachineWords))
            repositoryStartCommand(repository: repository.name, onStart: widget.onStartHere),
          if (!machines.contains(thisMachineWords)) ..._missingHere(view, organization, repository.name),
          if (!isAdmin) _reviewSaid(repository.review, repository: repository.name),
          if (isAdmin) ...[
            for (final policy in ['required', 'optional'])
              if (repository.review != policy) _reviewCommand(view, policy, repository: repository.name),
            if (repository.namesNoCentral && (repository.address ?? '').isNotEmpty)
              organizationCommand(
                id: 'nameCentral/${repository.name}',
                label: 'Name its central address…',
                run: () => _show(
                  OrganizationConfirmDialog(
                    widget.organization,
                    title: 'Name where a machine takes ${repository.name} from?',
                    words:
                        'A machine takes it from ${repository.address}, its own address. '
                        '$_byHandWords',
                    confirm: _showTheEntry,
                    change: OrganizationChange.nameRepositoryCentral,
                    input: {'project': view.name, 'repository': repository.name, 'central': repository.address!},
                  ),
                ),
              ),
            organizationCommand(
              id: 'removeRepository/${repository.name}',
              label: 'Remove…',
              danger: true,
              run: () => _show(
                OrganizationConfirmDialog(
                  widget.organization,
                  title: 'Remove ${repository.name} from ${view.name}?',
                  words:
                      'It is no longer part of the project. The repository itself stays where it is. '
                      '$_byHandWords',
                  confirm: _showTheEntry,
                  change: OrganizationChange.removeProjectRepository,
                  input: {'project': view.name, 'repository': repository.name},
                ),
              ),
            ),
          ],
        ],
        tooltip: 'What can be done with ${repository.name}',
      ),
    );
  }

  /// What brings [repository] to this computer, and to a machine of the organization, where it is on neither.
  List<Command> _missingHere(ProjectView view, OrganizationView? organization, String repository) {
    final here = widget.getMissing;
    if (here == null || organization == null) return const [];
    final none = organization.hosts.isEmpty;
    final alone =
        view.repositories
            .where((each) => !_machinesOf(view, organization, each.name).contains(thisMachineWords))
            .length ==
        1;
    final placed = machineOfRepository(organization, view.name, repository) != null;
    return [
      Command(
        id: 'organization.getHere/$repository',
        label: getOnThisMachine,
        detail: alone ? null : getsAllMissing,
        group: 'Organization',
        home: Home.organizationRow,
        run: () => here.get([repository]),
        unavailable: here.busy ? 'It is on its way.' : here.whyNot,
      ),
      if (none || !placed && hostsAdministeredBy(organization).isNotEmpty)
        Command(
          id: 'organization.putOnMachine/$repository',
          label: 'Put it on a machine…',
          group: 'Organization',
          home: Home.organizationRow,
          unavailable: none
              ? '${organization.name} has no machine yet'
              : widget.organization.busy
              ? 'Another change is still being asked for.'
              : null,
          run: () => unawaited(
            putProjectOnAMachine(
              context,
              organization: widget.organization,
              project: view.name,
              repository: repository,
              connections: widget.connections,
              onGiveToken: widget.onGiveToken,
            ),
          ),
        ),
    ];
  }

  Widget _members(ProjectView view, OrganizationView? organization, bool isAdmin) {
    final have = {for (final member in view.members) member.login};
    final candidates = [
      if (organization != null)
        for (final person in organization.holdingRoles)
          if (!have.contains(person.login)) person.login,
    ];
    return ProjectPartsSection(
      title: 'Members (${view.members.length})',
      notes: [
        if (isAdmin && view.roles.isEmpty)
          Text('Add a member: ${view.name} has no role to give yet.')
        else if (isAdmin && candidates.isEmpty)
          Text('Add a member: everyone holding a role in the organization is in ${view.name} already.'),
      ],
      action: isAdmin
          ? OutlinedButton(
              key: const ValueKey('organization.addMember'),
              onPressed: candidates.isEmpty || view.roles.isEmpty || widget.organization.busy
                  ? null
                  : () => _show(
                      OrganizationPersonDialog(
                        widget.organization,
                        base: view.revision,
                        people: candidates,
                        title: 'Add a member to ${view.name}',
                        personLabel: 'Person',
                        words:
                            'They are admitted on its machine, as ${view.roles.firstOrNull ?? 'a member'}; '
                            'the role can be changed in their row.',
                        confirm: 'Add',
                        change: OrganizationChange.addProjectMember,
                        input: (_, person) => {
                          'project': view.name,
                          'login': person,
                          'role': view.roles.firstOrNull ?? '',
                        },
                      ),
                    ),
              child: const Text('Add a member'),
            )
          : null,
      rows: rowsWithOrganizationChanges(
        widget.organization,
        scope: 'project-members ${view.name}',
        onReview: () => unawaited(_read()),
        rows: [
          for (final member in view.members)
            (
              name: member.login,
              row: _MemberRow(
                key: ValueKey('member ${member.login}'),
                member: member,
                me: organization?.me,
                // Removing or demoting the last project admin is the store's to refuse.
                // A developer is their Project Admin's; an admin, or a role to or from it, the Organization Admin's.
                // A last read not yet confirmed offers no change: it would carry that read's revision.
                changes:
                    !_unconfirmed && (organization?.mayChangeMember(member.role, isProjectAdmin: isAdmin) ?? isAdmin),
                roles: [
                  for (final role in view.roles)
                    if (!_unconfirmed && (organization?.mayChangeMember(role, isProjectAdmin: isAdmin) ?? isAdmin))
                      role,
                ],
                organization: widget.organization,
                view: view,
                onRemove: () => _show(
                  OrganizationConfirmDialog(
                    widget.organization,
                    base: view.revision,
                    title: 'Remove ${member.login} from ${view.name}?',
                    words:
                        '${member.login} is out of this project, and its machine locks them when it takes the change: '
                        'within five minutes, or at once on its Refresh.',
                    confirm: 'Remove',
                    change: OrganizationChange.removeProjectMember,
                    input: {'project': view.name, 'login': member.login},
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _MemberRow extends StatefulWidget {
  const _MemberRow({
    super.key,
    required this.member,
    required this.me,
    required this.changes,
    required this.roles,
    required this.organization,
    required this.view,
    required this.onRemove,
  });

  final ProjectMember member;
  final String? me;
  final bool changes;
  final List<String> roles;
  final Organization organization;
  final ProjectView view;
  final VoidCallback onRemove;

  @override
  State<_MemberRow> createState() => _MemberRowState();
}

class _MemberRowState extends State<_MemberRow> {
  String? _refusal;

  /// Asks for the refused change again, where it did nothing for want of a token.
  VoidCallback? _tryAgain;

  Future<void> _lock(bool lock) async {
    OrganizationRefused? refused;
    final refusal = await widget.organization.write(
      lock ? OrganizationChange.lockProjectMember : OrganizationChange.unlockProjectMember,
      {'project': widget.view.name, 'login': widget.member.login},
      base: widget.view.revision,
      onRefused: (whole) => refused = whole,
    );
    if (!mounted) return;
    setState(() {
      _refusal = refusal;
      _tryAgain = refused?.reason == noTokenGiven ? () => unawaited(_lock(lock)) : null;
    });
  }

  void _changeRole() {
    var role = widget.member.role;
    unawaited(
      showDialog<void>(
        context: context,
        builder: (_) => OrganizationChangeDialog(
          organization: widget.organization,
          title: 'Change the role of ${widget.member.login}',
          confirm: 'Change the role',
          base: widget.view.revision,
          body: (_, changed) => DropdownButtonFormField<String>(
            key: const Key('organization-member-role'),
            initialValue: role,
            decoration: InputDecoration(helperText: 'Choose a role other than ${widget.member.role}.'),
            items: [for (final choice in widget.roles) DropdownMenuItem(value: choice, child: Text(choice))],
            onChanged: (choice) {
              if (choice != null) role = choice;
              changed();
            },
          ),
          ask: () => role == widget.member.role
              ? null
              : (
                  change: OrganizationChange.changeProjectMemberRole,
                  input: {'project': widget.view.name, 'login': widget.member.login, 'role': role},
                ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final member = widget.member;
    final colors = Theme.of(context).colorScheme;
    final card = switch (member.standing) {
      CardStanding.trusted => 'Card trusted',
      CardStanding.notYet => 'Card not yet vouched for',
      CardStanding.refused => 'Card refused',
      CardStanding.revoked => 'Card revoked',
    };
    final me = member.login == widget.me;
    return ProjectPartRow(
      icon: Icons.person_outline,
      title: member.login,
      subtitle: [
        if (me) 'You',
        if (!me || member.standing != CardStanding.trusted) card,
        if (member.locked) 'locked',
      ].join(' · '),
      chip: switch (member.role) {
        ProjectView.adminRole => 'Project Admin',
        'developer' => 'Developer',
        final other => other,
      },
      below: [
        if (_refusal case final refusal?) ...[
          Text(refusal, style: TextStyle(color: colors.error)),
          if (_tryAgain case final again?)
            OutlinedButton(onPressed: widget.organization.busy ? null : again, child: const Text('Try again')),
          OrganizationVaultShut(widget.organization, key: ValueKey('vault-shut $refusal')),
        ],
      ],
      menu: widget.changes
          ? CommandMenu(
              commands: [
                organizationCommand(
                  id: 'lockMember/${member.login}',
                  label: member.locked ? 'Unlock' : 'Lock',
                  run: () => unawaited(_lock(!member.locked)),
                  unavailable: widget.organization.busy ? 'A change is being written.' : null,
                ),
                organizationCommand(
                  id: 'removeMember/${member.login}',
                  label: 'Remove…',
                  danger: true,
                  run: widget.onRemove,
                ),
                if (widget.roles.contains(member.role))
                  organizationCommand(
                    id: 'memberRole/${member.login}',
                    label: 'Change the role…',
                    run: _changeRole,
                    unavailable: widget.organization.busy ? 'Another change is still being asked for.' : null,
                  ),
              ],
              tooltip: 'What can be done with ${member.login}',
            )
          : null,
    );
  }
}

/// Refuses what is no plain repository address, without repeating what was given: it may hold a token.
String? _addressRefused(String address) {
  try {
    checkRepositoryAddress(address);
    return null;
  } on WorkspaceRefused {
    return 'The address must be a git@ or https address without a user name, password or token.';
  }
}

const _addressHelp = 'On the forge, under Code: the SSH one (git@…) or the HTTPS one. The address only, no token.';

class _AddressDialog extends StatefulWidget {
  const _AddressDialog(this.organization, this.view);

  final Organization organization;
  final ProjectView view;

  @override
  State<_AddressDialog> createState() => _AddressDialogState();
}

class _AddressDialogState extends State<_AddressDialog> {
  late final _address = TextEditingController(text: widget.view.address);

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => OrganizationChangeDialog(
    organization: widget.organization,
    base: widget.view.revision,
    title: 'The project repository of ${widget.view.name}',
    confirm: 'Change the address',
    body: (context, changed) => TextField(
      key: const Key('organization-project-address'),
      controller: _address,
      autofocus: true,
      decoration: const InputDecoration(labelText: 'Address', helperText: _addressHelp, helperMaxLines: 2),
      onChanged: (_) => changed(),
    ),
    invalid: () => _addressRefused(_address.text.trim()),
    ask: () => _address.text.trim().isEmpty
        ? null
        : (
            change: OrganizationChange.changeProjectRepository,
            input: {'project': widget.view.name, 'address': _address.text.trim()},
          ),
  );
}

class _AddRepositoryDialog extends StatefulWidget {
  const _AddRepositoryDialog(this.organization, this.view);

  final Organization organization;
  final ProjectView view;

  @override
  State<_AddRepositoryDialog> createState() => _AddRepositoryDialogState();
}

class _AddRepositoryDialogState extends State<_AddRepositoryDialog> {
  final _name = TextEditingController();
  final _address = TextEditingController();
  late bool _requireReview = widget.organization.reviewForNewRepositories(widget.view) != 'optional';

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => OrganizationChangeDialog(
    organization: widget.organization,
    title: 'Add a repository to ${widget.view.name}',
    confirm: _showTheEntry,
    body: (context, changed) => FieldColumn(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(_byHandWords),
        TextField(
          key: const Key('organization-repository-name'),
          controller: _name,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Name', helperText: 'What it is called in this project.'),
          onChanged: (_) => changed(),
        ),
        TextField(
          key: const Key('organization-repository-address'),
          controller: _address,
          decoration: const InputDecoration(labelText: 'Address', helperText: _addressHelp, helperMaxLines: 2),
          onChanged: (_) => changed(),
        ),
        SwitchListTile(
          key: const Key('organization-repository-review'),
          title: const Text('Require review'),
          subtitle: Text(
            _requireReview
                ? 'Work must be reviewed before it leaves the gate.'
                : 'Work may leave the gate without a review.',
          ),
          value: _requireReview,
          onChanged: (value) {
            _requireReview = value;
            changed();
          },
        ),
      ],
    ),
    invalid: () {
      if (!_repositoryName.hasMatch(_name.text.trim())) {
        return 'A repository name holds letters, digits, ".", "_" and "-", and opens with a letter or digit.';
      }
      if (_name.text.trim() == widget.view.name) {
        return 'A project cannot hold a repository of its own name. Give this one another name.';
      }
      return _addressRefused(_address.text.trim());
    },
    ask: () => _name.text.trim().isEmpty || _address.text.trim().isEmpty
        ? null
        : (
            change: OrganizationChange.addProjectRepository,
            input: {
              'project': widget.view.name,
              'repository': _name.text.trim(),
              // On a machine a task reads the machine's own forge; the address given is where the machine takes it from.
              ...switch (widget.organization.view?.localAddress(widget.view.name, _address.text.trim())) {
                final local? => {'address': local, 'central': _address.text.trim()},
                // With no machine yet what was typed is both, so the row needs no refiling when one comes.
                null => {'address': _address.text.trim(), 'central': _address.text.trim()},
              },
              'review': _requireReview ? 'required' : 'optional',
            },
          ),
  );
}

/// What a change to the project's own file does now: Porelo says the entry, and a project admin commits it.
const _byHandWords = 'Porelo changes no project file: it says the entry to write, and you commit it.';

/// The button that asks Porelo for that entry.
const _showTheEntry = 'Show the entry';
