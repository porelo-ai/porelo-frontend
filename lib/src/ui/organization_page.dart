import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart' show sha256;
import 'package:material_ui/material_ui.dart';
import 'package:porelo_host/porelo_host.dart' show checkHostName;

import '../app/desk.dart';
import '../app/this_computer.dart';
import '../app/host_runs.dart' show HostPreparation;
import '../app/commands.dart';
import '../app/identity.dart';
import '../app/key_recovery.dart' show BackupScope;
import '../app/organization_source.dart';
import '../app/shell_model.dart' show OrganizationSection;
import '../app/shown_text.dart' show oneLineShown;
import 'field_column.dart';
import 'choice_field.dart';
import 'expandable_list_row.dart';
import '../client/models.dart' show defaultProject;
import 'command_menu.dart';
import 'command_to_copy.dart';
import 'identity_view.dart';
import 'filtered_list_section.dart';
import '../app/project_getting.dart';
import '../app/settings.dart';
import 'page_explanation.dart';
import 'project_part_row.dart';
import 'organization_dialogs.dart';
import 'organization_token_words.dart';
import 'how_long.dart';
import 'key_recovery_dialog.dart';
import 'organization_host_pages.dart';
import 'pick_a_file.dart';
import 'placing_project_dialog.dart' show GiveHostToken;
import 'project_init_dialog.dart';
import 'tokens.dart';
import 'window_size.dart';

/// What is true of a project's name, as for any folder it becomes.
final _projectName = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]*$');

/// The existing address dialogs, shared by parent pages and the title bar.
List<Command> organizationAddressCommands(BuildContext context, Organization? organization) => [
  for (final creating in [false, true])
    Command(
      id: creating ? 'createOrganization' : 'chooseOrganization',
      label: creating
          ? 'Create an organization…'
          : organization?.view == null
          ? 'Choose a Porelo organization…'
          : 'Choose another Porelo organization…',
      group: 'Organization',
      home: Home.organizationRow,
      unavailable: organization == null
          ? 'No organization source is available on this computer.'
          : organization.busy
          ? 'Another change is still being asked for.'
          : null,
      run: () {
        if (organization == null || organization.busy) return;
        unawaited(
          showDialog<void>(
            context: context,
            builder: (_) => _AddressDialog(organization, creating: creating, replacing: organization.view != null),
          ),
        );
      },
    ),
];

/// Asks which organization this computer reads, in the same dialog as everywhere; ends once it is put away.
Future<void> chooseOrganizationAddress(BuildContext context, Organization organization) => showDialog<void>(
  context: context,
  builder: (_) => _AddressDialog(organization, replacing: organization.view != null),
);

/// Opens the existing card dialog before an organization has been chosen.
Command makeMyCardCommand(BuildContext context, Organization? organization) => Command(
  id: 'makeCard',
  label: 'Make my card…',
  group: 'Organization',
  home: Home.organizationRow,
  unavailable: organization == null
      ? 'No organization source is available on this computer.'
      : organization.busy
      ? 'Another change is still being asked for.'
      : null,
  run: () {
    if (organization == null || organization.busy) return;
    unawaited(showDialog<void>(context: context, builder: (_) => _KeyDialog(organization, adding: true)));
  },
);

/// The organization: who manages it, its people, its projects and its machines. Everyone reads all of it; a row's actions stand
/// behind its ⋮, for the person whose role they belong to.
class OrganizationPage extends StatefulWidget {
  /// Reads [organization].
  const OrganizationPage({
    this.settings,
    this.section,
    this.path = const [],
    this.refresh = 0,
    required this.organization,
    this.onProject,
    this.machinesOf,
    this.getHere,
    this.onHost,
    this.connections,
    this.onGiveToken,
    this.tokenBusy,
    this.identity,
    this.prepareMachine,
    this.onPrepare,
    this.preparing,
    this.onProtocol,
    this.takeOff,
    this.keys,
    this.pickFile = pickWithTheDesktop,
    this.pickFolder = pickFolderWithTheDesktop,
    super.key,
  });

  /// The section reached from the tree; absent for existing embedded callers.
  final OrganizationSection? section;

  /// Ancestors of the section, linking to the organization's facts.
  final List<LeafPathStep> path;

  /// Counts the window's reads: a higher one reads the projects' numbers of repositories again.
  final int refresh;

  /// Where the fold of the page's explanation is kept; none draws no explanation.
  final Settings? settings;

  /// The organization.
  final Organization organization;

  /// The local card, shared with the card dialog when this page runs in the frame.
  final IdentityModel? identity;

  /// Opens a project's page.
  final void Function(String project)? onProject;

  /// The machines a project lies on, the person's own among them; absent, those the organization names.
  final List<String> Function(String project)? machinesOf;

  /// How a project comes to this computer; null where that is not offered.
  final GetProjectHere? Function(String project)? getHere;

  /// Opens a host's page for its host admin.
  final void Function(String host)? onHost;

  /// This person's connections to the machines, absent where this computer has none to make.
  final HostConnections? connections;

  /// Gives the host admin's token to a machine; answers the words to show, if any.
  final GiveHostToken? onGiveToken;

  /// Why a machine cannot be given the token now, as while it is being given it; null where it can.
  final String? Function(String host)? tokenBusy;

  /// *Set up a machine…*, absent where this computer offers none.
  final Command? prepareMachine;

  /// Prepares the machine named, absent where this computer offers none.
  final void Function(String host)? onPrepare;

  /// The preparation running for a machine on this computer, as *My machines* shows it; null where none runs.
  final HostPreparation? Function(String host)? preparing;

  /// Opens a running preparation's protocol.
  final void Function(HostPreparation run)? onProtocol;

  /// Taking Porelo off a machine, as its row offers it to who may.
  final Command Function(OrganizationHost host)? takeOff;

  /// Runs the person's key commands in a terminal, absent where this computer offers none.
  final KeyCommands? keys;

  /// Chooses the file of a card someone handed over.
  final PickAFile pickFile;

  /// Chooses a checkout folder to preview before signing it into a project.
  final PickAFolder pickFolder;

  @override
  State<OrganizationPage> createState() => _OrganizationPageState();
}

class _OrganizationPageState extends State<OrganizationPage> {
  @override
  void initState() {
    super.initState();
    unawaited(widget.section == OrganizationSection.projects ? _readProjectsAgain() : widget.organization.refresh());
    final identity = widget.identity;
    if (identity != null && !identity.busy) unawaited(identity.load());
    identity?.addListener(_readMyCardWhenIdle);
    _writing = widget.organization.busy;
    widget.organization.addListener(_afterAWrite);
  }

  @override
  void dispose() {
    widget.identity?.removeListener(_readMyCardWhenIdle);
    widget.organization.removeListener(_afterAWrite);
    super.dispose();
  }

  bool _writing = false;

  // Whether the card is to be read once more, where another read still ran when it was wanted.
  bool _cardToRead = false;

  void _readMyCardWhenIdle() {
    final identity = widget.identity;
    if (!_cardToRead || identity == null || identity.busy) return;
    _cardToRead = false;
    unawaited(identity.load());
  }

  /// A card the organization did not take is kept on this computer all the same, which the notice beside *Add me* says.
  void _afterAWrite() {
    final ended = _writing && !widget.organization.busy;
    _writing = widget.organization.busy;
    if (!ended || widget.organization.view?.myCard != null) return;
    _cardToRead = true;
    _readMyCardWhenIdle();
  }

  @override
  void didUpdateWidget(OrganizationPage old) {
    super.didUpdateWidget(old);
    if (old.identity != widget.identity) {
      old.identity?.removeListener(_readMyCardWhenIdle);
      widget.identity?.addListener(_readMyCardWhenIdle);
    }
    if (old.organization != widget.organization) {
      old.organization.removeListener(_afterAWrite);
      _writing = widget.organization.busy;
      widget.organization.addListener(_afterAWrite);
    }
    // A Refresh of the window reads the organization itself; the numbers are read here.
    if (old.refresh != widget.refresh && widget.section == OrganizationSection.projects) {
      unawaited(widget.organization.countRepositories());
    }
  }

  @override
  Widget build(BuildContext context) {
    final organization = widget.organization;
    return ListenableBuilder(
      // The connections too: what a machine says of a project waiting for its token is said on its row.
      listenable: Listenable.merge([organization, ?widget.connections, ?widget.identity]),
      builder: (context, _) {
        final view = organization.view;
        // Not lazy: an explanation being read stays open, and the warning can reach the owners.
        final page = SingleChildScrollView(
          key: const Key('organization-page'),
          padding: const EdgeInsets.all(Space.normal),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.identity case final identity?) IdentityRenewal(model: identity, showProblems: true),
              OrganizationChangeMark(organization),
              if (widget.section == null)
                if (widget.settings case final settings?) ...[
                  if (view == null) PageHead(title: 'Porelo organization', id: 'organization', settings: settings),
                ],
              if (view != null && widget.section == null) _head(context, organization, view),
              if (widget.section == null)
                if (widget.settings case final settings?)
                  PageExplanation(
                    id: 'organization',
                    settings: settings,
                    parts: <({String title, String words})>[
                      (
                        title: 'What is the Porelo organization?',
                        words:
                            'Who manages it, its people with their cards, its projects with their members, and its machines. '
                            'Porelo asks it whom to trust before anyone gets onto a machine.',
                      ),
                      (
                        title: 'Where it is kept',
                        words:
                            '${view == null ? '' : 'Kept in ${view.keptIn} · keys vouched for by ${view.vouchedBy}. '}'
                            'In a repository inside ${forgeOrganizationWords(view)}: one is not the other. The repository holds '
                            'the Porelo organization, and its name is yours to choose.',
                      ),
                      (
                        title: 'What you can do here',
                        words: 'Everyone reads all of it. Each action shows only for the role it belongs to.',
                      ),
                    ],
                  ),
              if (organization.noOrganization && view == null)
                _NoOrganization(
                  onChoose: () => _show(context, _AddressDialog(organization)),
                  onCreate: () => _show(context, _AddressDialog(organization, creating: true)),
                  onCard: () => _show(context, _KeyDialog(organization, adding: true)),
                )
              else if (organization.problem case final problem?)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: Space.small),
                  child: Text(problem, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ),
              if (view == null && widget.section != null)
                FilteredListSection(
                  title: widget.section!.label,
                  storageId: 'organization-${widget.section!.name}',
                  leaf: true,
                  read: false,
                  titleInAppBar: true,
                  path: widget.path,
                  subtitle: 'not read',
                  rows: const [],
                  busy: !organization.noOrganization && organization.problem == null,
                  problem: organization.problem,
                  explanation: _leafExplanation(),
                  onRetry: () => unawaited(organization.refresh()),
                  emptyWords: 'No organization has been read.',
                ),
              if (view != null) ..._organization(context, organization, view),
            ],
          ),
        );
        if (widget.section == null || widget.settings == null) return page;
        return PageExplanationScope(
          title: widget.section!.label,
          id: 'organization-${widget.section!.name}',
          settings: widget.settings!,
          child: page,
        );
      },
    );
  }

  Widget? _leafExplanation() {
    final section = widget.section;
    final settings = widget.settings;
    if (section == null || settings == null) return null;
    return PageExplanation(
      id: 'organization-${section.name}',
      settings: settings,
      parts: [
        (
          title: 'What is in ${section.label}?',
          words: switch (section) {
            OrganizationSection.people =>
              'People and their public cards. Each action shows only for the role it belongs to.',
            OrganizationSection.projects => 'Every project in this Porelo organization, its members and its machines.',
            OrganizationSection.machines => 'The organization’s machines, who manages them and what they carry.',
            OrganizationSection.owners => 'The people who can recover this Porelo organization and name its owners.',
            OrganizationSection.admins => 'The people who manage the organization’s people, projects and machines.',
          },
        ),
      ],
    );
  }

  void _show(BuildContext context, Widget dialog) =>
      unawaited(showDialog<void>(context: context, builder: (_) => dialog));

  Future<void> _replaceLostKey(OrganizationView view, Organization organization) async {
    await widget.keys!.replaceLostKey(
      context,
      places: [
        if (view.owners.contains(view.me)) const BackupScope.organization(),
        for (final host in view.hosts)
          if (host.admins.contains(view.me)) BackupScope.host(host.name),
      ],
      base: view.revision,
    );
    await organization.refresh();
  }

  Future<void> _makeBackupKey(OrganizationView view, Organization organization) async {
    await widget.keys!.makeBackup(context, scope: const BackupScope.organization(), base: view.revision);
    await organization.refresh();
  }

  /// The page's one line: a normal state is not described, a departure is, and a warning never folds away.
  Widget _head(BuildContext context, Organization organization, OrganizationView view) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    void show(Widget dialog) => unawaited(showDialog<void>(context: context, builder: (_) => dialog));
    final read = howLongSince(organization.readAt);
    final card = view.myCard?.standing;
    final onlyOwner = view.isOwner && view.owners.length == 1 && !view.ownersWithBackup.contains(view.me);
    final readWords = read == null ? null : Text('read $read ago', style: text.bodySmall);
    final narrow = MediaQuery.sizeOf(context).width < Sizes.dialog;
    return Row(
      children: [
        Expanded(
          child: Wrap(
            spacing: Space.small,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(view.name, style: text.titleLarge),
              if (widget.settings case final settings?) PageExplanationButton(id: 'organization', settings: settings),
              if (card != null && card != CardStanding.trusted)
                Text(
                  _myCardWords(view),
                  key: const Key('organization-card-warning'),
                  style: TextStyle(color: scheme.error),
                ),
              if (onlyOwner)
                TextButton.icon(
                  key: const Key('organization-owner-warning'),
                  style: TextButton.styleFrom(foregroundColor: scheme.error, visualDensity: VisualDensity.compact),
                  onPressed: () {
                    setState(() => _ownersAsked++);
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      final owners = _ownersPlace.currentContext;
                      if (owners != null && owners.mounted) unawaited(Scrollable.ensureVisible(owners));
                    });
                  },
                  icon: const Icon(Icons.warning_amber, size: Sizes.rowIcon),
                  label: const Text('only owner, no backup key'),
                ),
              if (narrow) ?readWords,
            ],
          ),
        ),
        if (!narrow) ?readWords,
        IconButton(
          key: const Key('organization-refresh'),
          tooltip: 'Read it again',
          onPressed: () => unawaited(organization.refresh()),
          icon: const Icon(Icons.refresh),
        ),
        CommandMenu(
          key: const Key('organization-menu'),
          tooltip: 'What can be done with ${view.name}',
          commands: [
            _command(
              'chooseOrganization',
              'Choose another Porelo organization…',
              () => show(_AddressDialog(organization, replacing: true)),
            ).command,
            _command(
              'createAnotherOrganization',
              'Create another Porelo organization…',
              () => show(_AddressDialog(organization, creating: true, replacing: true)),
            ).command,
          ],
        ),
      ],
    );
  }

  final _ownersPlace = GlobalKey();

  /// How often the warning has asked for the owners: each time opens their list again.
  int _ownersAsked = 0;

  List<Widget> _organization(BuildContext context, Organization organization, OrganizationView view) {
    void show(Widget dialog) => unawaited(showDialog<void>(context: context, builder: (_) => dialog));
    return [
      if (view.myCard == null)
        if (widget.identity?.card case final kept? when !kept.revoked)
          _CardNotFiled(view: view)
        else
          _NoCard(view: view, onAdd: () => show(_KeyDialog(organization, adding: true))),
      if (view.stale)
        Text(
          key: const Key('organization-stale'),
          [
            'This is the state Porelo kept, not one it checked just now; it may have moved on.',
            lastChecked(view.checkedAt),
            // While its check runs, nothing has stopped it yet.
            if (view.staleWhy case final why? when !organization.reading) 'Why: ${why.words}',
          ].join(' '),
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      if (view.staleWhy?.cause == noTokenGiven && !organization.reading)
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton(
            key: const Key('organization-token-again'),
            onPressed: () => unawaited(organization.refresh()),
            child: const Text('Try again'),
          ),
        ),
      for (final note in view.notes) Text(note),
      // A leaf's head starts the page, right under the title bar.
      if (widget.section == null) const SizedBox(height: Space.normal),
      if (widget.section == null || widget.section == OrganizationSection.people) _people(view, organization, show),
      if (widget.section == null || widget.section == OrganizationSection.projects) _projects(view, organization, show),
      if (widget.section == null || widget.section == OrganizationSection.machines) _hosts(view, organization, show),
      if (widget.section == null || widget.section == OrganizationSection.owners)
        KeyedSubtree(key: _ownersPlace, child: _owners(view, organization, show)),
      if (widget.section == null || widget.section == OrganizationSection.admins)
        ?_organizationAdmins(
          view,
          organization,
          show,
          leaf: widget.section != null,
          path: widget.path,
          explanation: _leafExplanation(),
        ),
    ];
  }

  Widget _people(OrganizationView view, Organization organization, void Function(Widget) show) => FilteredListSection(
    title: 'People',
    leaf: widget.section != null,
    titleInAppBar: widget.section != null,
    path: widget.path,
    explanation: _leafExplanation(),
    busy: organization.busy,
    readAt: organization.readAt,
    problem: organization.problem,
    onRetry: () => unawaited(organization.refresh()),
    subtitle:
        '${counted(view.persons.length, 'person', 'people')} · '
        '${counted(view.persons.where((person) => person.standing == CardStanding.notYet).length, 'card waits', 'cards wait')}',
    storageId: 'organization-people',
    collapsible: true,
    sorts: [
      SectionSort('Name', (row) => view.persons[row].login),
      SectionSort('State', (row) => _standingWords(view.persons[row])),
    ],
    rows: [
      for (final person in view.persons)
        (
          words: '${person.login} ${_standingWords(person)}',
          child: _Row(
            icon: person.standing == CardStanding.revoked ? Icons.person_off_outlined : Icons.person_outline,
            title: person.login == view.me ? '${person.login} (you)' : person.login,
            subtitle: _personWords(view, person),
            state: _standingWords(person),
            tone: _toneOf(person.standing),
            actions: [
              if (person.login == view.me && view.holdsRoles) ...[
                _command('changeCard', 'Change my key', () => show(_KeyDialog(organization, adding: false))),
                _command(
                  'withdrawCard',
                  'Withdraw my card',
                  danger: true,
                  () => show(
                    OrganizationConfirmDialog(
                      organization,
                      title: 'Withdraw your card?',
                      words:
                          'Your key is revoked, and each machine takes that within five minutes, or at once on its '
                          'Refresh. You hold no role until you come back with a new card and a new key. Your places '
                          'in projects and on machines stay under your login: to leave them for good, have yourself '
                          'removed from each as well.',
                      confirm: 'Withdraw my card',
                      change: OrganizationChange.revokeCard,
                      input: {'login': view.me},
                    ),
                  ),
                ),
              ],
              // Not gated on the card's standing: a revoked key is what this replaces.
              if (person.login == view.me && widget.keys != null)
                _command('replaceLostKey', 'Replace a lost key…', () => unawaited(_replaceLostKey(view, organization))),
              if (person.login != view.me && view.isOrganizationAdmin)
                _command(
                  'replaceCard/${person.login}',
                  'Accept a new card…',
                  () => show(_AcceptCardDialog(organization, login: person.login, pickFile: widget.pickFile)),
                ),
              if (person.login != view.me && view.isOrganizationAdmin && person.standing != CardStanding.revoked)
                _command(
                  'revokeCard/${person.login}',
                  'Revoke the card…',
                  danger: true,
                  () => show(
                    OrganizationConfirmDialog(
                      organization,
                      title: "Revoke ${person.login}'s card?",
                      words:
                          "${person.login}'s key is revoked, and each machine takes that within five minutes, or at once "
                          'on its Refresh. They hold no role until they come back with a new card and a new key. Their '
                          'places in projects and on machines stay under their login: to put them out, also remove them '
                          'from each project and machine.',
                      confirm: 'Revoke the card',
                      change: OrganizationChange.revokeCard,
                      input: {'login': person.login},
                    ),
                  ),
                ),
            ],
          ),
        ),
    ],
  ).withOrganizationChanges(organization, names: [for (final person in view.persons) person.login]);

  /// Whether only the projects the person is in are listed: until they choose, where they are in any.
  bool? _onlyMine;

  Widget _projects(OrganizationView view, Organization organization, void Function(Widget) show) {
    // Among the other lists of one page there is no switch, so nothing is left out there.
    final onlyMine = widget.section != null && (_onlyMine ?? view.projects.any((project) => _isIn(view, project)));
    final shown = [
      for (final project in view.projects)
        if (!onlyMine || _isIn(view, project)) project,
    ];
    final colors = Theme.of(context).colorScheme;
    return FilteredListSection(
      title: 'Projects',
      leaf: widget.section != null,
      titleInAppBar: widget.section != null,
      path: widget.path,
      explanation: _leafExplanation(),
      busy: organization.busy,
      // Read just now it needs no age; a kept state does.
      readAt: view.stale ? organization.readAt : null,
      problem: organization.problem ?? organization.countingProblem,
      onRetry: () => unawaited(_readProjectsAgain()),
      subtitle: onlyMine
          ? '${shown.length} of ${counted(view.projects.length, 'project', 'projects')}'
          : counted(view.projects.length, 'project', 'projects'),
      storageId: 'organization-projects',
      actionAtEdge: true,
      collapsible: widget.section == null,
      openWhenCompact: widget.section != null,
      sorts: [
        SectionSort('Name', (row) => shown[row].name),
        SectionSort('State', (row) => _standingIn(view, shown[row])),
        SectionSort('Machine', (row) => _machinesOf(view, shown[row].name).join(' ')),
      ],
      commands: [
        if (view.isOrganizationAdmin)
          _command('addProject', 'Add a project', () => show(_AddProjectDialog(organization, view))).command,
      ],
      beforeRows: [
        Padding(
          padding: const EdgeInsets.only(bottom: Space.normal),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilterChip(
              key: const Key('organization-only-mine'),
              label: const Text('Only projects I am in'),
              selected: onlyMine,
              selectedColor: colors.primaryContainer,
              checkmarkColor: colors.onPrimaryContainer,
              labelStyle: TextStyle(color: onlyMine ? colors.onPrimaryContainer : colors.onSurface),
              side: BorderSide(color: colors.outline),
              onSelected: (on) => setState(() => _onlyMine = on),
            ),
          ),
        ),
      ],
      rows: [
        for (final project in shown)
          (
            words: '${project.name} ${project.admins.join(' ')} ${_standingIn(view, project)}',
            child: _projectRow(view, organization, project, show),
          ),
      ],
    ).withOrganizationChanges(
      organization,
      names: [for (final project in shown) project.name],
      reviewProject: widget.onProject,
    );
  }

  List<String> _machinesOf(OrganizationView view, String project) =>
      widget.machinesOf?.call(project) ?? view.machinesOf(project);

  Future<void> _readProjectsAgain() async {
    await widget.organization.refresh();
    if (mounted) await widget.organization.countRepositories();
  }

  /// What [host] said last of each project it waits for the token for, in words.
  Map<String, String> _waitsOn(OrganizationView view, OrganizationHost host) {
    final forge = organizationForgeName(view);
    return {
      for (final project in host.projects)
        project: ?heardWaitingWords(
          widget.connections,
          host.name,
          widget.connections?.heard(host.name)?.of(project),
          forge,
        ),
    };
  }

  /// One project's row: who it has, where it is, and what its machine waits for before it takes it.
  Widget _projectRow(
    OrganizationView view,
    Organization organization,
    OrganizationProject project,
    void Function(Widget) show,
  ) {
    final waits = projectWaits(view, widget.connections, project.name);
    final forge = organizationForgeName(view);
    final unopened = view.saysNoRepository(project);
    final here = widget.getHere?.call(project.name);
    final carrying = [
      for (final host in hostsAdministeredBy(view))
        if (host.name == project.host || host.projects.contains(project.name)) host.name,
    ];
    final open = unopened || widget.onProject == null ? null : () => widget.onProject!(project.name);
    final actions = [
      if (open != null) _command('goToProject/${project.name}', 'Go to the project', open),
      if (here != null)
        _Action(
          organizationCommand(
            id: 'getHere/${project.name}',
            label: getOnThisMachine,
            run: here.get,
            unavailable: here.busy ? 'It is on its way.' : here.whyNot,
          ),
          danger: false,
        ),
      // It files what a checkout holds in the project's own repository, so that comes first.
      if (!unopened && (view.isOrganizationAdmin || (view.holdsRoles && project.admins.contains(view.me))))
        _command(
          'initializeProject/${project.name}',
          'Fill it from a checkout…',
          () =>
              show(ProjectInitDialog(organization: organization, project: project.name, pickFolder: widget.pickFolder)),
        ),
      for (final wait in waits)
        if (wait.said.waitsForToken)
          _Action(
            giveTokenCommand(
              host: wait.host,
              project: project.name,
              forge: forge,
              give: widget.onGiveToken == null ? null : (host) => unawaited(widget.onGiveToken!(host)),
              busy: () => widget.tokenBusy?.call(wait.host),
              hidden: !hostsAdministeredBy(view).any((host) => host.name == wait.host),
            ),
            danger: false,
          ),
      // Its placing waiting for the token is followed again from here, as it was put on.
      if ((!view.carriedWhole(project.name) ||
              waits.any((wait) => hostsAdministeredBy(view).any((host) => host.name == wait.host))) &&
          hostsAdministeredBy(view).isNotEmpty)
        _command(
          'putOnMachine/${project.name}',
          'Put it on a machine…',
          () => unawaited(
            putProjectOnAMachine(
              context,
              organization: organization,
              project: project.name,
              connections: widget.connections,
              onGiveToken: widget.onGiveToken,
            ),
          ),
        ),
      // A project divided among machines names no single one, and each of this person's gives up its own part.
      for (final machine in carrying)
        _command(
          carrying.length == 1 ? 'takeOffMachine/${project.name}' : 'takeOffMachine/${project.name}/$machine',
          carrying.length == 1 ? 'Take it off the machine…' : 'Take it off $machine…',
          danger: true,
          () => show(takeProjectOffTheMachine(organization, project: project.name, machine: machine)),
        ),
      if (view.isOrganizationAdmin) ...[
        _command(
          'addProjectAdmin/${project.name}',
          'Add an admin…',
          () => show(
            OrganizationPersonDialog(
              organization,
              people: [
                for (final person in view.holdingRoles)
                  if (!project.admins.contains(person.login)) person.login,
              ],
              title: 'Another admin of ${project.name}',
              personLabel: 'Project Admin',
              words:
                  'They may change its members and repositories. An owner may do this much in a project, for '
                  'when its admins have lost their keys, and nothing else there.',
              confirm: 'Add them',
              change: OrganizationChange.addProjectMember,
              // A member already there is added by nothing: their role is what changes.
              changeFor: (person) => project.members.contains(person)
                  ? OrganizationChange.changeProjectMemberRole
                  : OrganizationChange.addProjectMember,
              input: (_, person) => {'project': project.name, 'login': person, 'role': 'admin'},
            ),
          ),
        ),
        for (final admin in project.admins)
          _command(
            'removeProjectAdmin/${project.name}/$admin',
            'Remove $admin as admin…',
            danger: true,
            () => show(
              OrganizationConfirmDialog(
                organization,
                title: 'Remove $admin as an admin of ${project.name}?',
                words: project.admins.length == 1
                    ? '$admin is its last admin: nobody can change this project until you add another.'
                    : '$admin leaves the project, and its other admins go on.',
                confirm: 'Remove',
                change: OrganizationChange.removeProjectMember,
                input: {'project': project.name, 'login': admin},
              ),
            ),
          ),
        _command(
          'changeProjectAdmin/${project.name}',
          'Change the Project Admin…',
          () => show(
            OrganizationPersonDialog(
              organization,
              title: 'Another Project Admin for ${project.name}',
              personLabel: 'Project Admin',
              words: 'They become the first admin on its card, and may change its members and repositories.',
              confirm: 'Name them',
              change: OrganizationChange.changeProjectAdmin,
              input: (_, person) => {'project': project.name, 'admin': person},
            ),
          ),
        ),
        _command(
          'removeProject/${project.name}',
          'Remove the project…',
          danger: true,
          () => show(
            OrganizationConfirmDialog(
              organization,
              title: 'Remove ${project.name}?',
              words: _removingProjectWords(project),
              confirm: 'Remove the project',
              change: OrganizationChange.removeProject,
              input: {'project': project.name},
            ),
          ),
        ),
      ],
    ];
    return ProjectPartRow(
      key: ValueKey('organization-project-row ${project.name}'),
      icon: Icons.folder_outlined,
      title: project.name,
      subtitle: _projectWords(view, project, _machinesOf(view, project.name)),
      chip: _standingIn(view, project),
      below: [
        for (final wait in waits) Text('${wait.host} ${waitingWords(wait.said, forge)}'),
        if (here?.refused case final why?) Text(why, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        if (unopened) _noRepository(view, organization, project, show),
      ],
      menu: actions.isEmpty
          ? null
          : CommandMenu(
              commands: [for (final action in actions) action.command],
              tooltip: 'What can be done with ${project.name}',
            ),
      onTap: open,
    );
  }

  /// What comes next for a project with no Git repository: its Project Admin makes it, here.
  Widget _noRepository(
    OrganizationView view,
    Organization organization,
    OrganizationProject project,
    void Function(Widget) show,
  ) => Wrap(
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: Space.normal,
    runSpacing: Space.small,
    children: [
      if (view.holdsRoles && project.admins.contains(view.me)) ...[
        Text('${project.name} has no Git repository yet.', key: ValueKey('no-repository ${project.name}')),
        FilledButton(
          key: ValueKey('organization.createRepository ${project.name}'),
          onPressed: () => show(CreateRepositoryDialog(organization, project.name)),
          child: const Text("Create the project's Git repository"),
        ),
      ] else
        Text(
          '${project.name} has no Git repository yet. It waits for ${project.admins.isEmpty ? 'its Project Admin' : project.admins.join(' or ')}.',
          key: ValueKey('no-repository ${project.name}'),
        ),
    ],
  );

  Widget _hosts(OrganizationView view, Organization organization, void Function(Widget) show) => FilteredListSection(
    title: 'Machines',
    leaf: widget.section != null,
    titleInAppBar: widget.section != null,
    path: widget.path,
    explanation: _leafExplanation(),
    busy: organization.busy,
    readAt: organization.readAt,
    problem: organization.problem,
    onRetry: () => unawaited(organization.refresh()),
    subtitle: counted(view.hosts.length, 'machine', 'machines'),
    storageId: 'organization-hosts',
    collapsible: true,
    openWhenCompact: false,
    sorts: [
      SectionSort('Name', (row) => view.hosts[row].name),
      SectionSort('State', (row) => _hostWords(view.hosts[row])),
    ],
    commands: [
      // Each machine's row sets it up; the heading only says why none can be, where so.
      if (widget.prepareMachine case final prepare? when !prepare.available) prepare,
      if (view.isOrganizationAdmin)
        _command(
          'addHost',
          'Add a machine',
          () => show(
            OrganizationPersonDialog(
              organization,
              title: 'Add a machine to ${view.name}',
              nameLabel: 'Name',
              nameHint: 'e.g. build-2',
              personLabel: 'First Machine Admin',
              words:
                  "The machine's card is added with its name and first Machine Admin. The Machine Admin enters its address "
                  "and SSH key when they set the machine up, then puts projects on it and names further Machine "
                  "Admins, all on the machine's page under My machines.",
              confirm: 'Add the machine',
              check: (name) {
                try {
                  checkHostName(name);
                  return null;
                } on FormatException {
                  return 'Use one DNS label for the machine name.';
                }
              },
              change: OrganizationChange.addHost,
              input: (name, person) => {'host': name, 'admin': person},
            ),
          ),
        ).command,
    ],
    rows: [
      for (final host in view.hosts)
        (
          words: '${host.name} ${host.admins.join(' ')} ${host.projects.join(' ')} ${_hostWords(host)}',
          child: OrganizationMachineRow(
            key: ValueKey('organization-machine ${host.name}'),
            view: view,
            host: host,
            words: _hostWords(host, waits: _waitsOn(view, host)),
            connections: widget.connections,
            onOpen: () => widget.onHost?.call(host.name),
            onPrepare: widget.onPrepare == null ? null : () => widget.onPrepare!(host.name),
            preparation: widget.preparing?.call(host.name),
            onProtocol: widget.onProtocol,
            onGiveToken: widget.onGiveToken == null ? null : () => unawaited(widget.onGiveToken!(host.name)),
            commands: [
              openHostForgeCommand(
                host: host.name,
                connections: widget.connections,
                hasForge: host.webPort != null,
                onRefused: (words) {
                  if (mounted) ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(words)));
                },
              ),
              if (widget.takeOff != null &&
                  (view.mayRemove(host) || (view.holdsRoles && host.admins.contains(view.me))))
                widget.takeOff!(host),
              for (final action in <_Action>[
                if (view.holdsRoles && widget.onHost != null && host.admins.contains(view.me) && host.address != null)
                  _command('openHost/${host.name}', 'Go to the machine', () => widget.onHost!(host.name)),
                if (view.holdsRoles && host.admins.contains(view.me) && host.hasNoReach)
                  _command(
                    'enterHost/${host.name}',
                    'Enter address and key…',
                    () => show(HostAddressDialog(organization, host)),
                  ),
                if (view.mayRemove(host))
                  _command(
                    'removeHost/${host.name}',
                    'Remove the machine…',
                    danger: true,
                    () => show(
                      OrganizationConfirmDialog(
                        organization,
                        title: 'Remove ${host.name}?',
                        words: _removingHostWords(host),
                        confirm: 'Remove the machine',
                        change: OrganizationChange.removeHost,
                        input: {'host': host.name},
                      ),
                    ),
                  ),
              ])
                action.command,
            ],
          ),
        ),
    ],
  ).withOrganizationChanges(organization, names: [for (final host in view.hosts) host.name]);

  Widget _owners(OrganizationView view, Organization organization, void Function(Widget) show) => FilteredListSection(
    title: 'Organization owners',
    leaf: widget.section != null,
    titleInAppBar: widget.section != null,
    path: widget.path,
    explanation: _leafExplanation(),
    busy: organization.busy,
    readAt: organization.readAt,
    problem: organization.problem,
    onRetry: () => unawaited(organization.refresh()),
    subtitle: counted(view.owners.length, 'owner', 'owners'),
    storageId: 'organization-owners',
    reveal: _ownersAsked == 0 ? null : 'owners $_ownersAsked',
    collapsible: true,
    openWhenCompact: false,
    commands: [
      if (view.isOwner)
        _command(
          'addOrganizationOwner',
          'Add an organization owner',
          () => show(
            OrganizationPersonDialog(
              organization,
              title: 'Another organization owner of ${view.name}',
              personLabel: 'Organization owner',
              people: [
                for (final person in view.holdingRoles)
                  if (!view.owners.contains(person.login)) person.login,
              ],
              words: 'They may change its projects, its machines and its owners, as you may.',
              confirm: 'Name them',
              change: OrganizationChange.addOrganizationOwner,
              input: (_, person) => {'login': person},
            ),
          ),
        ).command,
    ],
    rows: [
      for (final owner in view.owners)
        (
          words: owner,
          child: _Row(
            icon: Icons.shield_outlined,
            title: owner == view.me ? '$owner (you)' : owner,
            state: _cardState(view, owner),
            subtitle: view.ownersWithBackup.contains(owner)
                ? 'organization owner · has a backup key'
                : 'organization owner',
            actions: [
              if (owner == view.me && view.isOwner && widget.keys != null)
                _command('makeBackupKey', 'Make a backup key…', () => unawaited(_makeBackupKey(view, organization))),
              // The last owner cannot be removed, so nothing offers it.
              if (view.isOwner && view.owners.length > 1)
                _command(
                  'removeOrganizationOwner/$owner',
                  'Remove',
                  danger: true,
                  () => show(
                    OrganizationConfirmDialog(
                      organization,
                      title: 'Remove $owner as an organization owner?',
                      words: owner == view.me
                          ? 'You no longer change its projects, its machines or its owners.'
                          : '$owner no longer changes its projects, its machines or its owners.',
                      confirm: 'Remove',
                      change: OrganizationChange.removeOrganizationOwner,
                      input: {'login': owner},
                    ),
                  ),
                ),
            ],
          ),
        ),
    ],
  ).withOrganizationChanges(organization, names: view.owners);
}

/// One action in a row of the organization's page.
Widget? _organizationAdmins(
  OrganizationView view,
  Organization organization,
  void Function(Widget) show, {
  bool leaf = false,
  List<LeafPathStep> path = const [],
  Widget? explanation,
}) {
  final listed = view.organizationAdmins;
  if (listed == null && !view.isOwner && !leaf) return null;
  final admins = listed ?? const <String>[];
  return FilteredListSection(
    title: 'Organization Admins',
    leaf: leaf,
    titleInAppBar: leaf,
    read: listed != null,
    beforeRows: [if (listed == null) const Text('Organization owners do this work until admins are listed.')],
    path: path,
    explanation: explanation,
    subtitle: listed == null
        ? 'not read · owners do this work until admins are listed'
        : counted(admins.length, 'organization admin', 'organization admins'),
    emptyWords: listed == null
        ? 'No separate admin list has been read. Organization owners do this work.'
        : 'No Organization Admins listed.',
    busy: organization.busy,
    readAt: organization.readAt,
    problem: organization.problem,
    onRetry: () => unawaited(organization.refresh()),
    storageId: 'organization-admins',
    collapsible: true,
    openWhenCompact: false,
    commands: [
      if (view.isOwner)
        _command(
          'addOrganizationAdmin',
          'Add an Organization Admin',
          () => show(
            OrganizationPersonDialog(
              organization,
              title: 'List an Organization Admin of ${view.name}',
              personLabel: 'Organization Admin',
              people: [
                for (final person in view.holdingRoles)
                  if (!admins.contains(person.login)) person.login,
              ],
              words: listed == null
                  ? 'From this first listing on, only the people listed do this work: an owner not listed no longer '
                        'does, and may list themselves.'
                  : 'They may change its cards, projects and machines, and name the admins of those.',
              confirm: 'List them',
              change: OrganizationChange.addOrganizationAdmin,
              input: (_, person) => {'login': person},
            ),
          ),
        ).command,
    ],
    rows: [
      for (final admin in admins)
        (
          words: admin,
          child: _Row(
            icon: Icons.admin_panel_settings_outlined,
            title: admin == view.me ? '$admin (you)' : admin,
            state: _cardState(view, admin),
            subtitle: 'Organization Admin',
            actions: [
              if (view.isOwner)
                _command(
                  'removeOrganizationAdmin/$admin',
                  'Remove…',
                  danger: true,
                  () => show(
                    OrganizationConfirmDialog(
                      organization,
                      title: 'Remove $admin as an Organization Admin?',
                      words: admins.length == 1
                          ? '$admin is the last one listed: nobody does this work until you list another.'
                          : '$admin no longer changes its cards, projects or machines.',
                      confirm: 'Remove',
                      change: OrganizationChange.removeOrganizationAdmin,
                      input: {'login': admin},
                    ),
                  ),
                ),
            ],
          ),
        ),
    ],
  ).withOrganizationChanges(organization, names: admins);
}

/// Adds a project; whoever names themselves makes its repository in the same step, and says about review here.
class _AddProjectDialog extends StatefulWidget {
  const _AddProjectDialog(this.organization, this.view);

  final Organization organization;
  final OrganizationView view;

  @override
  State<_AddProjectDialog> createState() => _AddProjectDialogState();
}

class _AddProjectDialogState extends State<_AddProjectDialog> {
  String? _review;

  @override
  Widget build(BuildContext context) => OrganizationPersonDialog(
    widget.organization,
    title: 'Add a project to ${widget.view.name}',
    nameLabel: 'Name',
    nameHint: 'e.g. sprint7-demo',
    personLabel: 'Project Admin',
    words:
        "The project's card is added to the Porelo organization now. Its Project Admin makes the project's Git "
        'repository and signs its first project.yml when they create its Git repository, on its row here, then adds '
        "its members. No machine is chosen here: a machine's admin puts the project on it. A project cannot hold a "
        'repository of its own name, so name it apart from its first repository.',
    confirm: 'Add the project',
    check: (name) => name.toLowerCase() == defaultProject
        ? 'Default is the project every machine has. Give this one another name.'
        : _projectName.hasMatch(name)
        ? null
        : 'A project name holds letters, digits, ".", "_" and "-", and opens with a letter or digit.',
    change: OrganizationChange.addProject,
    input: (name, person) => {'project': name, 'admin': person, if (person == widget.view.me) 'review': _review!},
    ready: (person) => person != widget.view.me || _review != null,
    below: (person, changed) => person != widget.view.me
        ? null
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: Space.small),
              const Text("You are its Project Admin, so its Git repository is created with it, with your forge token."),
              ProjectReviewChoice(
                review: _review,
                onChosen: (review) {
                  setState(() => _review = review);
                  changed();
                },
              ),
            ],
          ),
  );
}

class _Action {
  const _Action(this.command, {required this.danger});

  final Command command;
  final bool danger;
}

_Action _command(String id, String label, VoidCallback run, {bool danger = false}) => _Action(
  organizationCommand(id: id, label: label, run: run, danger: danger),
  danger: danger,
);

bool _isIn(OrganizationView view, OrganizationProject project) =>
    project.admins.contains(view.me) || project.members.contains(view.me);

String _myCardWords(OrganizationView view) => switch (view.myCard?.standing) {
  null => 'My card: none yet',
  CardStanding.trusted => 'My card: filed, trusted',
  CardStanding.notYet => 'My card: filed, not yet vouched for',
  CardStanding.refused => 'My card: refused',
  CardStanding.revoked => 'My card: revoked',
};

String _personWords(OrganizationView view, OrganizationPerson person) => [
  person.key ?? 'its key could not be read',
  if (person.expires case final expires?) 'until $expires',
  if (view.owners.contains(person.login)) 'organization owner',
  for (final host in view.hosts)
    if (host.admins.contains(person.login)) 'Machine Admin of ${host.name}',
  for (final project in view.projects)
    if (project.admins.contains(person.login))
      'Project Admin of ${project.name}'
    else if (project.members.contains(person.login))
      'developer of ${project.name}',
].join(' · ');

String _cardState(OrganizationView view, String login) {
  final person = view.persons.where((person) => person.login == login).firstOrNull;
  return person == null ? 'not read' : _standingWords(person);
}

String _standingWords(OrganizationPerson person) => switch (person.standing) {
  CardStanding.trusted => (person.words?.isEmpty ?? true) ? 'trusted' : person.words!,
  CardStanding.notYet => (person.words?.isEmpty ?? true) ? 'not yet vouched for' : person.words!,
  CardStanding.refused => (person.words?.isEmpty ?? true) ? 'refused' : person.words!,
  CardStanding.revoked => 'revoked',
};

_Tone _toneOf(CardStanding standing) => switch (standing) {
  CardStanding.trusted => _Tone.good,
  CardStanding.notYet => _Tone.waiting,
  CardStanding.refused => _Tone.bad,
  CardStanding.revoked => _Tone.bad,
};

/// What a project has, who is in it and where it is, with why its number of repositories is not this moment's.
String _projectWords(OrganizationView view, OrganizationProject project, List<String> machines) {
  final cause = project.repositoriesCause;
  return [
    if (project.repositories case final count?)
      '${counted(count, 'repository', 'repositories')}'
          '${cause == null || project.repositoriesReadAt == null ? '' : ' at ${timeSaid(project.repositoriesReadAt!)}'}',
    peopleOf(project),
    machines.isEmpty ? 'on no machine yet' : 'on ${machines.join(' and ')}',
    // A project without its repository says so in a line of its own.
    if (!view.saysNoRepository(project) && (cause != null || project.repositories == null))
      repositoriesCauseWords(cause ?? 'not-read-yet', organizationForgeName(view)),
  ].join(' · ');
}

String _standingIn(OrganizationView view, OrganizationProject project) => !view.holdsRoles
    ? 'your card holds no role'
    : project.admins.contains(view.me)
    ? 'you are its admin'
    : project.members.contains(view.me)
    ? 'you are a member'
    : 'you are not a member';

/// A machine's facts; a project it said last it waits for the token for, a key of [waits], is never called carried.
String _hostWords(OrganizationHost host, {Map<String, String> waits = const {}}) => [
  if (host.address case final address?) host.port == null ? address : _reach(address, host.port!) else 'no address yet',
  if (host.admins.isEmpty)
    'no Machine Admin'
  else if (host.admins.length == 1)
    'Machine Admin ${host.admins.single}'
  else
    'Machine Admins ${host.admins.join(', ')}',
  // One the machine waits for the token for is put on it, not carried; its row says what it waits for.
  if (host.projects.isEmpty)
    'carries no project'
  else ...[
    if (host.projects.where((project) => !waits.containsKey(project)) case final carried when carried.isNotEmpty)
      'carries ${carried.join(', ')}',
    if (waits.isNotEmpty) 'put on it: ${waits.keys.join(', ')}',
  ],
].join(' · ');

String _reach(String address, int port) => address.contains(':') ? '[$address]:$port' : '$address:$port';

String _removingProjectWords(OrganizationProject project) => [
  'Its card and its members leave the organization.',
  if (project.host case final host?) 'It is still on $host, and its Machine Admins take it off.',
  'Its repositories stay where they are.',
].join(' ');

String _removingHostWords(OrganizationHost host) => [
  'Its card leaves the organization.',
  if (host.projects.isNotEmpty) 'It still carries ${host.projects.join(', ')}.',
  'The machine itself keeps running.',
].join(' ');

class _NoCard extends StatelessWidget {
  const _NoCard({required this.view, required this.onAdd});

  final OrganizationView view;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(Space.normal),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: Space.normal,
        runSpacing: Space.small,
        children: [
          const Icon(Icons.person_add_outlined),
          SizedBox(
            width: Sizes.dialogSmall,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('You are not in ${view.name} yet', style: Theme.of(context).textTheme.titleSmall),
                const Text(
                  'Add your card so that a Project Admin can add you to a project and a machine can admit you.',
                ),
              ],
            ),
          ),
          FilledButton(key: const ValueKey('organization.addCard'), onPressed: onAdd, child: const Text('Add me')),
        ],
      ),
    ),
  );
}

/// The person's card is kept on this computer and not in the organization: Porelo makes no second one, so what files
/// or proposes the kept one is named in place of *Add me*.
class _CardNotFiled extends StatelessWidget {
  const _CardNotFiled({required this.view});

  final OrganizationView view;

  /// Where a terminal reaches the Porelo of this computer, which holds the card.
  static String get _where => desk.isWindows
      ? 'a terminal of your WSL distribution'
      : desk.isMac
      ? 'a terminal of your Lima VM'
      : 'a terminal';

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(Space.normal),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.person_add_outlined),
          const SizedBox(width: Space.normal),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('You are not in ${view.name} yet', style: Theme.of(context).textTheme.titleSmall),
                Text(
                  'Your card is kept on this computer, but this window cannot file it. Run this command in $_where: '
                  'it files your card, or proposes it to an Organization Admin.',
                ),
                const SizedBox(height: Space.small),
                const CommandToCopy(command: 'porelo org join', textKey: Key('organization-join-command')),
                const SizedBox(height: Space.small),
                Text(
                  'On a new computer it first needs a Porelo-Vault, which “porelo vault init” makes, and in it your token '
                  'for ${view.vouchedBy}.',
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

enum _Tone { plain, good, waiting, bad }

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.state,
    this.tone = _Tone.plain,
    this.actions = const [],
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? state;
  final _Tone tone;
  final List<_Action> actions;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final beside = WindowSize.chipBeside(constraints.maxWidth);
      final small = Theme.of(context).textTheme.bodySmall;
      final said = state != null && state!.isNotEmpty ? state : null;
      final toneWords = switch (tone) {
        _Tone.plain => said,
        _Tone.good => 'trusted',
        _Tone.waiting => 'not yet vouched for',
        _Tone.bad => 'refused',
      };
      return ConstrainedBox(
        constraints: const BoxConstraints(minHeight: Sizes.listRowHeight),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.small),
          child: Row(
            children: [
              Icon(icon),
              const SizedBox(width: Space.small),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Tooltip(
                      message: title,
                      child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                    Text(subtitle, style: small, maxLines: 2, overflow: TextOverflow.ellipsis),
                    if (!beside && said != null) StateChip(said, toneWords: toneWords),
                  ],
                ),
              ),
              if (beside && said != null) ...[
                const SizedBox(width: Space.normal),
                Flexible(child: StateChip(said, toneWords: toneWords)),
              ],
              if (actions.isNotEmpty) ...[
                const SizedBox(width: Space.small),
                CommandMenu(
                  commands: [for (final action in actions) action.command],
                  tooltip: 'What can be done with $title',
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}

/// What a computer naming no organization offers: to name one, to make one, and the card making one needs.
class _NoOrganization extends StatelessWidget {
  const _NoOrganization({required this.onChoose, required this.onCreate, required this.onCard});

  final VoidCallback onChoose;
  final VoidCallback onCreate;
  final VoidCallback onCard;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(Space.normal),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('This computer reads no Porelo organization yet', style: Theme.of(context).textTheme.titleSmall),
          const Text(
            'Name the one you belong to by its repository. To start a new one you need a card on this computer first.',
          ),
          const SizedBox(height: Space.small),
          Wrap(
            spacing: Space.small,
            runSpacing: Space.small,
            children: [
              FilledButton(
                key: const ValueKey('chooseOrganization'),
                onPressed: onChoose,
                child: const Text('Choose the Porelo organization…'),
              ),
              OutlinedButton(
                key: const ValueKey('createOrganization'),
                onPressed: onCreate,
                child: const Text('Create the Porelo organization…'),
              ),
              OutlinedButton(key: const ValueKey('makeCard'), onPressed: onCard, child: const Text('Make my card…')),
            ],
          ),
        ],
      ),
    ),
  );
}

/// Asks for an organization's address: to read it here, or to fill the empty repository at it as a new one.
class _AddressDialog extends StatefulWidget {
  const _AddressDialog(this.organization, {this.creating = false, this.replacing = false});

  final Organization organization;
  final bool creating;
  final bool replacing;

  @override
  State<_AddressDialog> createState() => _AddressDialogState();
}

class _AddressDialogState extends State<_AddressDialog> {
  final _address = TextEditingController();

  /// What Core said of the address now typed, or why it could not say.
  List<FoundingNeed>? _needs;
  String? _needsRefused;
  bool _checking = false;
  int _asked = 0;

  /// The adapters Porelo said fit the address now typed, where it cannot choose between them, and the chosen one.
  List<String> _adapters = const [];
  String? _adapter;

  void _askWhichAdapter(List<String> names) {
    _adapters = names;
    if (!names.contains(_adapter)) _adapter = null;
  }

  Future<void> _check(FoundingChecks checks, VoidCallback changed) async {
    if (!mounted) return;
    final asked = ++_asked;
    setState(() {
      _checking = true;
      _needs = null;
      _needsRefused = null;
    });
    List<FoundingNeed>? needs;
    String? refused;
    List<String>? adapters;
    try {
      needs = await checks.checkFounding(_address.text.trim(), replace: widget.replacing, forgeAdapter: _adapter);
      adapters = needs.where((need) => need.asksForAnAdapter).firstOrNull?.forgeAdapters;
    } on OrganizationRefused catch (refusal) {
      refused = refusal.wordsHere;
      if (refusal.forgeAdapters.isNotEmpty) adapters = refusal.forgeAdapters;
    } on Exception {
      refused = 'Porelo could not say what creating needs here.';
    }
    // An answer of an address since changed says nothing of this one.
    if (!mounted || asked != _asked) return;
    setState(() {
      _checking = false;
      _needs = needs;
      _needsRefused = refused;
      // An answer that names none leaves a question already asked as it stands.
      if (adapters != null) _askWhichAdapter(adapters);
    });
    changed();
  }

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => OrganizationChangeDialog(
    organization: widget.organization,
    title: widget.creating
        ? (widget.replacing ? 'Create another Porelo organization' : 'Create the Porelo organization')
        : widget.replacing
        ? 'Choose another Porelo organization'
        : 'Choose the Porelo organization',
    confirm: widget.creating ? 'Create it' : 'Choose it',
    body: (context, changed) => FieldColumn(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.creating && widget.replacing)
              const Text(
                'Make an empty repository on your forge first: Porelo does not make it. This computer reads one '
                'Porelo organization, so it will read the new one instead of this one. This one stays on its forge, '
                'and you can choose it again.',
              )
            else if (widget.creating)
              const Text(
                'Make an empty repository on your forge first: Porelo does not make it. Give its address here, and '
                'your card goes in as its first, and only, owner.',
              )
            else if (widget.replacing)
              const Text(
                'This computer reads one Porelo organization, so it will read that one instead of this one. An empty '
                'repository cannot be chosen here: it is filled by Create another Porelo organization…',
              )
            else
              const Text(
                'An empty repository is not chosen but filled: cancel this and use Create the Porelo organization…',
              ),
            const SizedBox(height: Space.small),
            Text(
              'A Porelo organization lives in a repository inside ${forgeOrganizationWords(null)}, outside every '
              'machine: a machine follows it, and cannot hold it.',
            ),
          ],
        ),
        FieldGroup(
          field: TextField(
            key: const Key('organization-address'),
            controller: _address,
            autofocus: true,
            decoration: InputDecoration(
              labelText: "The Porelo organization's repository address",
              errorText: _holdsCredential(_address.text.trim())
                  ? 'The address only: no password or token, so it stays out of what other programs can read.'
                  : null,
            ),
            onChanged: (_) {
              _asked++;
              _checking = false;
              _needs = null;
              _needsRefused = null;
              // Chosen for the old address alone.
              _askWhichAdapter(const []);
              changed();
            },
          ),
          explanation: widget.creating && _address.text.trim().toLowerCase().startsWith('https://')
              ? const Text(
                  'A machine follows a Porelo organization with an ssh key of its own, so no machine can follow an '
                  'https address. If it is to have machines, give the ssh form: git@…',
                  key: Key('organization-https-word'),
                )
              : null,
        ),
        if (widget.creating)
          if (widget.organization.source case final FoundingChecks checks)
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    key: const Key('organization-founding-check'),
                    onPressed: _checking || _address.text.trim().isEmpty || _holdsCredential(_address.text.trim())
                        ? null
                        : () => unawaited(_check(checks, () => changed())),
                    child: Text(_checking ? 'Asking…' : 'What does creating it need?'),
                  ),
                ),
                if (_needsRefused case final refused?) Text(refused, key: const Key('organization-founding-refused')),
                for (final need in _needs ?? const <FoundingNeed>[])
                  Padding(
                    padding: const EdgeInsets.only(top: Space.small),
                    child: Row(
                      key: ValueKey('organization-founding ${need.name}'),
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(switch (need.state) {
                          'ready' => Icons.check_circle_outline,
                          'missing' => Icons.error_outline,
                          _ => Icons.help_outline,
                        }, size: Sizes.rowIcon),
                        const SizedBox(width: Space.small),
                        Expanded(
                          child: Text(switch (need.next) {
                            _ when need.asksForAnAdapter => severalForgeAdaptersWords,
                            final next? when next.isNotEmpty => '${need.words} $next',
                            _ => need.words,
                          }),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
        if (_adapters.isNotEmpty) ...[
          ChoiceField<String>(
            id: const Key('organization-forge-adapter'),
            label: 'The adapter that serves this forge',
            choices: [for (final name in _adapters) Choice(name, oneLineShown(name, most: 80))],
            value: _adapter,
            onChanged: (name) {
              _adapter = name;
              // Asked for the adapter before it alone; an answer still on its way too.
              _asked++;
              _checking = false;
              _needs = null;
              _needsRefused = null;
              changed();
            },
          ),
        ],
      ],
    ),
    onRefused: (refused) {
      if (mounted && refused.forgeAdapters.isNotEmpty) setState(() => _askWhichAdapter(refused.forgeAdapters));
    },
    ask: () =>
        _address.text.trim().isEmpty ||
            _holdsCredential(_address.text.trim()) ||
            (_adapters.isNotEmpty && _adapter == null)
        ? null
        : (
            change: widget.creating ? OrganizationChange.createOrganization : OrganizationChange.chooseOrganization,
            input: {'address': _address.text.trim(), if (widget.replacing) 'replace': 'yes', 'forgeAdapter': ?_adapter},
          ),
  );
}

/// The fingerprint of the key a card names, as the person's own view shows it; null where it names none.
@visibleForTesting
String? fingerprintOfCard(String card) {
  final key = RegExp(r'^key: "ssh-ed25519 ([A-Za-z0-9+/=]+)', multiLine: true).firstMatch(card)?.group(1);
  if (key == null) return null;
  final hash = base64Encode(sha256.convert(base64Decode(key)).bytes);
  return 'SHA256:${hash.replaceAll('=', '')}';
}

/// Puts the new card a person handed over in place of their lost key's. It shows what the card says first, since
/// accepting lets whoever holds that key in wherever the person was.
class _AcceptCardDialog extends StatefulWidget {
  const _AcceptCardDialog(this.organization, {required this.login, required this.pickFile});

  final Organization organization;
  final String login;
  final PickAFile pickFile;

  @override
  State<_AcceptCardDialog> createState() => _AcceptCardDialogState();
}

class _AcceptCardDialogState extends State<_AcceptCardDialog> {
  String? _file;
  String? _fingerprint;
  String? _unread;

  Future<void> _choose(VoidCallback changed) async {
    final file = await widget.pickFile(title: "Choose ${widget.login}'s new card");
    if (file == null) return;
    String? fingerprint;
    String? unread;
    try {
      fingerprint = fingerprintOfCard(await readTextFile(file));
      if (fingerprint == null) unread = 'This is no card: it names no key.';
    } on FormatException {
      unread = 'This is no card: it names no key.';
    } on Object catch (error) {
      final why = fileRefusal(error);
      if (why == null) rethrow;
      unread = 'It could not be read: $why.';
    }
    if (!mounted) return;
    _file = file;
    _fingerprint = fingerprint;
    _unread = unread;
    changed();
  }

  @override
  Widget build(BuildContext context) => OrganizationChangeDialog(
    organization: widget.organization,
    title: "Accept ${widget.login}'s new card?",
    confirm: 'Accept the card',
    body: (context, changed) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Space.small,
      children: [
        Text(
          'For a person who lost their key. Ask ${widget.login}, by a way you trust, whether this key is theirs: '
          'whoever holds it comes in wherever they were.',
        ),
        OutlinedButton(
          key: const Key('organization-card-file'),
          onPressed: () => unawaited(_choose(changed)),
          child: Text(_file ?? 'Choose the card file…'),
        ),
        if (_unread case final unread?) Text(unread, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        if (_fingerprint case final fingerprint?)
          SelectableText('Its key: $fingerprint', key: const Key('organization-card-key')),
      ],
    ),
    ask: () => _fingerprint == null
        ? null
        : (change: OrganizationChange.replaceCard, input: {'login': widget.login, 'card': _file!}),
  );
}

/// Files the person's own card, or changes its key, from the keys this computer offers.
class _KeyDialog extends StatefulWidget {
  const _KeyDialog(this.organization, {required this.adding});

  final Organization organization;
  final bool adding;

  @override
  State<_KeyDialog> createState() => _KeyDialogState();
}

class _KeyDialogState extends State<_KeyDialog> {
  String _me(OrganizationView? view) =>
      widget.adding || view == null ? (_login.text.trim().isEmpty ? 'you' : _login.text.trim()) : view.me;

  late final Future<List<OrganizationKey>> _keys = widget.organization.source.myKeys();
  String? _chosen;
  final _login = TextEditingController();
  final _name = TextEditingController();
  final _email = TextEditingController();

  @override
  void initState() {
    super.initState();
    _login.text = widget.organization.view?.me ?? '';
  }

  @override
  void dispose() {
    _login.dispose();
    _name.dispose();
    _email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // No organization read yet: a card can still be made here, which creating one needs.
    final view = widget.organization.view;
    final vouchedBy = view?.vouchedBy ?? 'Your forge';
    return FutureBuilder<List<OrganizationKey>>(
      future: _keys,
      builder: (context, snapshot) {
        // Changing the key offers no key the card already has: Core refuses that as no change.
        final keys = [
          for (final key in snapshot.data ?? const <OrganizationKey>[])
            if (widget.adding || key.fingerprint != view?.myCard?.key) key,
        ];
        // Asked each time: choosing rebuilds only the dialog around this, so a value kept here would stay the first.
        OrganizationKey? chosenKey() => keys.where((key) => key.fingerprint == _chosen).firstOrNull ?? keys.firstOrNull;
        return OrganizationChangeDialog(
          organization: widget.organization,
          title: !widget.adding
              ? 'Change my key'
              : view == null
              ? 'Make my card'
              : 'Add me to ${view.name}',
          confirm: !widget.adding
              ? 'Change my key'
              : view == null
              ? 'Make my card'
              : 'Add my card',
          body: (context, changed) => FieldColumn(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.adding) ...[
                TextField(
                  key: const Key('organization-card-login'),
                  controller: _login,
                  decoration: InputDecoration(
                    labelText: view == null ? 'Your login at your forge' : 'Your login at $vouchedBy',
                  ),
                  onChanged: (_) => changed(),
                ),
                TextField(
                  key: const Key('organization-card-name'),
                  controller: _name,
                  decoration: const InputDecoration(labelText: 'Your name'),
                  onChanged: (_) => changed(),
                ),
                TextField(
                  key: const Key('organization-card-email'),
                  controller: _email,
                  decoration: const InputDecoration(labelText: 'Your email, if you want it on your card'),
                  onChanged: (_) => changed(),
                ),
              ] else
                Text('Login: ${view?.me ?? ''}'),
              if (snapshot.hasError)
                Text('${snapshot.error}')
              else if (snapshot.connectionState != ConnectionState.done)
                const Text('Asking for your keys…')
              else if (keys.isEmpty)
                Text(
                  widget.adding
                      ? 'No key is in your ssh agent. Add one to it, then open this again.'
                      : 'Your ssh agent holds no other key. Add the new one to it, then open this again.',
                )
              else
                FieldGroup(
                  field: DropdownButtonFormField<String>(
                    key: const Key('organization-key'),
                    isExpanded: true,
                    initialValue: chosenKey()?.fingerprint,
                    decoration: const InputDecoration(labelText: 'Your key'),
                    items: [
                      for (final key in keys)
                        DropdownMenuItem(
                          value: key.fingerprint,
                          child: Text(
                            key.label.isEmpty ? key.fingerprint : '${key.fingerprint} (${key.label})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (fingerprint) {
                      _chosen = fingerprint;
                      changed();
                    },
                  ),
                  explanation: Text(switch (chosenKey()?.vouched) {
                    true => '$vouchedBy lists this key for ${_me(view)}',
                    false => '$vouchedBy does not list this key for ${_me(view)}: add it there first.',
                    null =>
                      '$vouchedBy could not say whether this key is yours; the organization asks when it is filed.',
                  }),
                ),
            ],
          ),
          ask: () {
            final key = chosenKey();
            if (key == null ||
                key.vouched == false ||
                (widget.adding && (_login.text.trim().isEmpty || _name.text.trim().isEmpty))) {
              return null;
            }
            return (
              change: widget.adding ? OrganizationChange.addCard : OrganizationChange.changeCard,
              input: {
                'key': key.fingerprint,
                if (widget.adding) ...{
                  'login': _login.text.trim(),
                  'name': _name.text.trim(),
                  if (_email.text.trim().isNotEmpty) 'email': _email.text.trim(),
                },
              },
            );
          },
        );
      },
    );
  }
}

/// Whether [address] carries more before its host than the `git@` an ssh address has.
bool _holdsCredential(String address) {
  // A repository's address has no query: what stands there is a token, or nothing it needs.
  if (address.contains('?') || address.contains('#')) return true;
  final carried = RegExp(r'^[A-Za-z][A-Za-z0-9+.-]*://([^/@]*)@').firstMatch(address)?.group(1);
  return carried != null && carried != 'git';
}
