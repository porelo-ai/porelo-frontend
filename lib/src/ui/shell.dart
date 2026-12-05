import 'shell_services.dart';

import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/start_terminals.dart';
import '../app/start_form.dart';
import '../app/finder_run.dart';
import '../app/daemon_life.dart';
import '../app/forge_tokens.dart';
import '../app/vault_acts.dart';
import '../app/push_trials.dart';
import '../app/central_release.dart';
import '../app/desk.dart';
import '../app/log_files.dart';
import '../app/environment_tokens.dart';
import '../app/homeserver_forwards.dart';
import '../app/host_progress.dart' show HostProgress;
import '../app/host_forge_token.dart';
import '../app/host_pull_requests.dart' show PullRequestsRefusedRow;
import '../app/host_runs.dart';
import '../app/host_actions.dart';
import '../app/product.dart';
import '../app/forge.dart';
import '../app/forge_connection.dart';
import '../app/forge_records.dart';
import '../app/machine_actions.dart';
import '../app/new_work.dart';
import '../app/project_forge.dart';
import '../app/window_leaving.dart';
import '../app/push_approval.dart';
import '../app/push_approval_acts.dart';
import '../app/block_navigation.dart';
import '../app/keyboard_home.dart';
import 'shell/block_dialogs.dart';
import 'shell/push_dialogs.dart';
import '../app/machine_tools.dart';
import '../app/machine_watch.dart';
import '../app/window_refresh.dart';
import '../app/machine_clearing.dart';
import '../app/login_forward.dart';
import '../app/attention.dart';
import '../app/commands.dart';
import '../app/fleet_backend.dart';
import '../app/fleet_model.dart';
import '../app/declared_hand_on.dart';
import '../app/organization_source.dart';
import '../app/token_giving.dart';
import '../app/porelo_organization_source.dart';
import '../app/start_refusals.dart' show SignInsNeeded;
import '../app/start_agents.dart';
import '../app/start_work.dart';
import '../app/templates.dart';
import '../app/vault.dart';
import '../app/window_log.dart' show LogLevel;
import '../app/machines.dart';
import '../app/vault_unlock.dart';
import '../app/hand_in.dart';
import '../app/ssh_console.dart';
import '../app/unattended_run.dart';
import '../app/work_actions.dart';
import '../app/running_work.dart';
import '../app/start_run.dart';
import '../app/default_project.dart';
import '../app/machine_page_start.dart';
import '../app/needs_you_acts.dart';
import '../app/page_project.dart';
import '../app/provider_import.dart';
import '../app/running_shown.dart';
import '../app/tree_place.dart';
import 'shell/host_token_steps.dart';
import 'shell/machine_vault_buttons.dart';
import 'shell/organization_detail.dart';
import 'shell/work_dialogs.dart';
import '../app/forges_in_settings.dart';
import 'shell/forget_dialogs.dart';
import 'shell/run_command.dart';
import 'shell/shell_block_frame.dart';
import 'shell/shell_window.dart';
import 'shell/start_form_view.dart';
import 'shell/work_user_dialog.dart';
import '../app/key_recovery.dart';
import 'key_recovery_dialog.dart';
import 'organization_access_dialogs.dart';
import 'central_release_view.dart';
import 'clearing_view.dart';
import '../app/settings.dart';
import '../app/shell_command_ports.dart';
import '../app/shell_commands.dart';
import '../app/shell_model.dart';

import '../app/block_host.dart' show WindowBlockHost;
import '../app/block_panels.dart';
import '../app/block_tasks.dart';
import 'block_shell.dart';

import 'package:porelo_frontend/client.dart';

import 'attention_view.dart';
import 'command_finder.dart';
import 'clearance_mode_view.dart';
import 'emergency_stop_view.dart';
import 'connection_wizard.dart';
import '../app/fetch_here.dart';
import 'unlock_terminal.dart';
import 'project_deletion_view.dart';
import 'machine_details_page.dart';
import 'filtered_list_section.dart';
import 'shell/daemon_dialogs.dart';
import 'shell/host_token_dialogs.dart';
import 'shell/vault_act_dialog.dart';
import 'start_agents_view.dart';
import '../app/agent_sign_in.dart';
import 'widening_view.dart';
import 'gate_view.dart';
import 'push_trial_dialog.dart';
import 'leaving.dart';
import 'log_view.dart';
import 'machine_switcher.dart';
import 'narrowing_view.dart';
import 'panes.dart';
import 'identity_view.dart';
import 'grant_view.dart';
import 'project_forge_view.dart';
import 'organization_page.dart';
import 'page_explanation.dart';
import 'page_words.dart';
import 'default_view.dart';
import 'forges_page.dart';
import 'peers_view.dart';
import 'prepare_view.dart';
import 'shell/carry_credential.dart';
import 'shell/machine_body.dart';
import 'shell/machine_facts.dart';
import 'shell/machine_one_page.dart';
import 'shell/machine_section.dart';
import 'shell/machine_tool_page.dart';
import 'shell/machine_vault_page.dart';
import 'shell/machines_facts.dart';
import 'shell/opened_view.dart';
import 'shell/prepare_wizard.dart';
import 'shell/project_page.dart';
import 'refusal.dart';
import 'tokens.dart';
import 'window_size.dart';
import 'work_page.dart';
import 'host_dialog.dart';
import 'host_give_up_view.dart';
import 'shell/app_bar.dart';
import 'shell/explained.dart';
import 'shell/machine_area.dart';
import 'shell/machine_managing.dart';
import 'shell/my_projects.dart';
import 'shell/needs_you.dart';
import 'shell/new_work_dialogs.dart';
import 'shell/organizations_facts.dart';
import 'shell/rail.dart';
import 'shell/work_area.dart';
import '../app/machine_acts.dart';
import '../app/project_acts.dart';
import 'shell/about_dialog.dart';
import 'shell/forge_pages.dart';
import 'shell/keep_resolved_dialog.dart';
import 'shell/organization_pages.dart';
import 'shell/project_dialogs.dart';

/// The one window: a rail saying where you are, and that place beside it.
///
/// The rail is what needs a person and then every machine. A machine's place holds everything
/// about it: its title and menu, its projects, its work, and a status line of what it ran. The menu
/// bar keeps only what belongs to no machine. Everything else opens over the frame rather than
/// navigating away from it.
class Shell extends StatefulWidget {
  /// Constructor taking everything the frame renders and acts on.
  const Shell({required this.services, super.key});

  /// What the frame renders and acts on.
  final ShellServices services;

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  /// Fetches a waiting push into a clone of this computer, and keeps the folder per repository.
  late final FetchHere _fetchingHere = FetchHere(run: widget.services.runGitHere);

  /// The settings menu's button, which the menu leads the arrow keys from, and gives the keyboard back to once closed.
  final _optionsFocus = FocusNode(debugLabel: 'options-menu');

  /// The menu's first entry, the zoom in force, which takes the keyboard when the keyboard opens the menu, as a popup's
  /// first entry did; it is never disabled, and a submenu given the keyboard would open at once.
  final _firstChoiceFocus = FocusNode(debugLabel: 'options-menu first choice');

  /// What is on the machine being acted on while it is watched; null while it is listed and not watched yet, as while
  /// it reconnects, which every reader draws or answers as not answering. Switching machine changes everything drawn
  /// from it.
  FleetModel? get _fleet => widget.services.machines.watching(widget.services.machines.current);

  /// Says, where every page shows it, that nothing was done on [machine] (the selected one where none is named), as it is
  /// listed and not watched yet: what the person asked for is never lost without a word.
  void _notWatchedYet([Machine? machine]) {
    if (!mounted) return;
    final name = (machine ?? widget.services.machines.current).name;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          key: const Key('not-watched-yet'),
          content: Text(
            '$name is not answering yet, as it is being opened, so nothing was done. Try again once it '
            'answers.',
          ),
          duration: const Duration(seconds: 10),
          showCloseIcon: true,
        ),
      );
  }

  /// Says [words] in the status line of [on] (the selected machine where none is named) while it is watched, else where
  /// every page shows it.
  void _say(String words, {Machine? on}) {
    if (widget.services.machines.watching(on ?? widget.services.machines.current) case final fleet?) {
      return fleet.say(words);
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(key: const Key('said-while-not-watched'), content: Text(words), showCloseIcon: true));
  }

  /// What this window keeps of the machines it watches: their tools, the sections read, what follows a change.
  late final MachineWatch _watch;

  /// Asking every machine and the rest again, on a timer and by hand.
  late final WindowRefresh _refresh;

  Map<Machine, MachineTools> get _machineTools => _watch.tools;

  MachineTools _toolsFor(Machine machine) => _watch.toolsFor(machine);

  bool _stillWatching(Machine machine, MachineTools tools) => _watch.stillWatching(machine, tools);

  /// Forgets what the pages kept of [machine], which is no longer watched.
  void _forgetPagesOf(Machine machine) {
    _providerCards.remove(machine);
    _destinationCards.remove(machine);
    _sectionRetries.remove(machine);
    _vaultAskedFor.remove(machine);
  }

  /// Forgets the project page open under *Projects* and what it was opened from.
  void _leaveProjects() {
    _organizationProject = null;
    _organizationProjectFrom = null;
  }

  /// Forgets the host page open under *Machines* and what it was opened from.
  void _leaveMachines() {
    _organizationHost = null;
    _organizationHostFrom = null;
  }

  /// Forgets what a detail page was opened from where it is not the organization named.
  void _dropOriginsNotOf(String? name) {
    if (_organizationProjectFrom?.section == Section.organization && _organizationProjectFrom?.organization != name) {
      _organizationProjectFrom = null;
    }
    if (_organizationHostFrom?.section == Section.organization && _organizationHostFrom?.organization != name) {
      _organizationHostFrom = null;
    }
  }

  /// The use cases run on one machine, asking this window through what it is given.
  MachineActions get _machineActions => MachineActions(
    machines: widget.services.machines,
    operations: widget.services.operations,
    window: ShellWindow(
      mounted: () => mounted,
      services: () => widget.services,
      context: () => context,
      notWatchedYetOn: _notWatchedYet,
      sayOn: _say,
    ),
  );

  void _releaseTools(MachineTools tools) => _watch.release(tools);

  Machine get _toolMachine {
    final place = widget.services.shell.place;
    return place.section == Section.machine &&
            place.machine != null &&
            widget.services.machines.all.contains(place.machine)
        ? place.machine!
        : widget.services.machines.current;
  }

  Vault get _vault => _toolsFor(_toolMachine).vault;

  final _openedFocus = FocusNode(debugLabel: 'opened');
  final _scaffold = GlobalKey<ScaffoldState>();

  /// Starting the agent each repository of a project names, at one click.
  final _startingAgents = StartAgents();
  // The frame's own focus, so the keyboard works the moment the window opens and after anything
  // open over it closes.
  final _frameFocus = FocusNode(debugLabel: 'frame');
  late final Attention _attention;
  late final HostRuns _hostRuns;

  /// Stores a forge token a host says is missing, by the command the host names; what it refused is asked again.
  late final _forgeTokens = HostForgeTokens(
    widget.services.machines.setup.runOnTheMachine,
    onStored: (machine) => widget.services.machines.watching(machine)?.pullRequests.askAgain(),
  );

  VoidCallback? _openVaultForPullRequests(Machine machine) => _watch.openVaultForPullRequests(machine);

  /// A host that says the person's forge token is missing has it stored by itself, once in this window's run.
  void _storeMissingForgeTokens() {
    for (final row in _attention.openRows) {
      if (row.value case PullRequestsRefusedRow(:final machine, refusal: final MissingHostForgeToken missing)) {
        _forgeTokens.heard(machine, missing);
      }
    }
  }

  /// The host `main`s brought to central from a project's page, and what each said last.
  final _centralReleases = CentralReleases();

  /// A file being handed to work, and the last one's outcome.
  final _handing = HandingIn();

  /// What the open work's name has been handed, asked when it opens.
  final _handIns = HandInRecord();

  /// The homeservers joined from here, forwarded while the window runs.
  late final HomeserverForwards _homeservers;
  late final AppLifecycleListener _leaving;
  late final StartRun _starts;

  /// The unattended runs, by operation.
  Map<String, UnattendedRun> get _runs => _starts.runs;

  /// The sign-in offered on a start that failed while its agent read not signed in, by operation.
  Map<String, SigningIn> get _signInsAfterAFailedStart => _starts.signInsAfterAFailedStart;

  /// The sign-ins a start was refused for, offered under *Needs you* until the machine says signed in.
  final _signInsNeeded = SignInsNeeded();

  /// This build's version, stamped by the package build; a build from source says so.
  static const _version = windowVersion;

  @override
  void initState() {
    super.initState();
    _watch = MachineWatch(
      machines: widget.services.machines,
      shell: widget.services.shell,
      keys: () => widget.services.vault.devices.store,
      homeserversChanged: _homeserversChanged,
      centralReleases: _centralReleases,
      leaveSignIns: _leaveTheSignInsOfForgottenMachines,
      forgetPages: _forgetPagesOf,
      sectionReadAt: _sectionReadAt,
      identitiesHere: () => _hostRuns.identitiesHere,
      readIdentitiesHere: () => _hostRuns.readIdentitiesHere(),
      hostConnections: () => _hostConnections,
      organization: () => _organization,
      dropOriginsNotOf: _dropOriginsNotOf,
      leaveProjects: _leaveProjects,
      leaveMachines: _leaveMachines,
      changed: () => setState(() {}),
      afterTheFrame: (run) => WidgetsBinding.instance.addPostFrameCallback((_) => run()),
      daemonLife: () => _daemonLife,
      goToHealth: () => _goToMachineSection(MachineSection.health),
      notWatchedYet: _notWatchedYet,
      unlock: _unlockMachine,
      open: () => mounted,
    );
    _refresh = WindowRefresh(
      machines: widget.services.machines,
      shell: widget.services.shell,
      refreshSeconds: () => widget.services.settings.refreshSeconds,
      quietly: (reads) => _forgeTrust.quietly(reads),
      identity: () => widget.services.identity,
      refreshOrganization: () async => _organization?.refresh(),
      askHostsAgain: () {
        if (_organization?.view case final view?) _hostConnections?.askOnce(view, again: true);
      },
      askForgeRecordsAgain: () => _forgeRecords.askAgain(),
      readBlocks: () => unawaited(_blocks?.refresh()),
      readIdentitiesHere: () => unawaited(_hostRuns.readIdentitiesHere()),
      readHostAccessAgain: () async => widget.services.hostAccess?.readAgain(),
      actedOn: () => _fleet,
      toolMachine: () => _toolMachine,
      toolsFor: _toolsFor,
      changed: () => setState(() {}),
      open: () => mounted,
    );
    _starts = StartRun(
      machines: widget.services.machines,
      operations: widget.services.operations,
      starting: widget.services.starting,
      shell: widget.services.shell,
      sessions: widget.services.sessions,
      signInOn: _signInOn,
      notWatchedYet: _notWatchedYet,
      showNewTerminal: _workView.showNewTerminal,
      openSession: (task, machine) => _openSession(task, on: machine),
      changed: () => setState(() {}),
      open: () => mounted,
    );
    final initialTools = MachineTools.existing(
      vault: widget.services.vault,
      connections: widget.services.connections,
      inventory: widget.services.inventory,
      authentication: widget.services.authentication,
      readiness: widget.services.readiness,
    );
    // A recreated frame can receive observations already owned by a different machine.
    final vaultOwner = widget.services.vault.about;
    final connectionOwner = widget.services.connections.machine;
    final suppliedOwner = vaultOwner.isNotEmpty ? vaultOwner : connectionOwner;
    final unread =
        widget.services.vault.state == null &&
        !widget.services.vault.busy &&
        widget.services.vault.problem == null &&
        widget.services.connections.all.isEmpty &&
        !widget.services.connections.busy &&
        widget.services.connections.problem == null &&
        !widget.services.inventory.asked &&
        !widget.services.inventory.busy &&
        widget.services.inventory.problem == null &&
        widget.services.authentication.answer == null &&
        !widget.services.authentication.busy &&
        widget.services.authentication.problem == null &&
        widget.services.readiness.health == null &&
        !widget.services.readiness.busy &&
        widget.services.readiness.problem == null;
    final owner = suppliedOwner.isEmpty
        ? (unread ? widget.services.machines.current : null)
        : widget.services.machines.all.where((machine) => machine.name == suppliedOwner).firstOrNull;
    if (owner != null && (vaultOwner.isEmpty || connectionOwner.isEmpty || vaultOwner == connectionOwner)) {
      _machineTools[owner] = initialTools;
    }
    widget.services.machines.resumeAutomaticRetries();
    widget.services.shell.initializeNavigation(widget.services.machines.current);
    widget.services.shell.addListener(_followTreeTool);
    widget.services.shell.beforeNavigation = _beforeNavigation;
    widget.services.blocks?.frame = ShellBlockFrame(
      mounted: () => mounted,
      services: () => widget.services,
      context: () => context,
      forges: () => _forges,
      workView: _workView,
      openPageMachine: _openPageMachine,
      beforeNavigation: _beforeNavigation,
      notWatchedYet: _notWatchedYet,
      openWork: _openWork,
      openSessionOn: _openSession,
      offerTheSignIn: _offerTheSignInAStartNeeded,
      unlockMachine: _unlockMachine,
      openNeedsYouRow: _openNeedsYou,
      sayOn: _say,
    );
    _blockRowsChanged = _blocks?.railChanges?..addListener(_openBlockRows);
    if (_blocks != null) widget.services.shell.addListener(_revealTheBlocksRow);
    _blocks?.aboutChanges.addListener(_blocksSaid);
    // Not while this frame is built: whoever follows the model may stand above it.
    WidgetsBinding.instance.addPostFrameCallback((_) => _openBlockRows());
    widget.services.shell.blockAbove = (place) => _blocks?.above(place);
    widget.services.shell.addListener(_checkOrganizationPlace);
    _organization?.addListener(_checkOrganizationPlace);
    _observedMachine = widget.services.machines.current;
    widget.services.machines.addListener(_machineChanged);
    widget.services.machines.addListener(_forgeRecords.look);
    _forges.addListener(_forgeRecords.look);
    final source = widget.services.organizationSource;
    if (source is PoreloOrganizationSource) {
      source.prepareForgeWrite = (repository) =>
          prepareOrganizationForge(context, repository, _forges, open: widget.services.sessions.openTerminal);
      source.confirmForgeHost = _forgeTrust.ask;
    }
    if (widget.services.settingsDropped) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            key: Key('settings-dropped'),
            content: Text(settingsDroppedWords),
            duration: Duration(minutes: 1),
            showCloseIcon: true,
          ),
        );
      });
    }
    _hostRuns = HostRuns(
      widget.services.machines,
      hostAccess: widget.services.hostAccess,
      onReady: _hostReady,
      say: _say,
      // This computer's own daemon, asked afresh over its own socket for each run: its vault keeps hosts' identities.
      identities: () async {
        final here = widget.services.thisComputer();
        await here.open();
        return here;
      },
    );
    // What the finder offers to give up is known from the start, not only once the Vault page was shown.
    unawaited(_hostRuns.readIdentitiesHere());
    // A read of the organization or the proven identity changes what a host admin is offered at once.
    widget.services.hostAccess?.addListener(_homeserversChanged);
    // Made before the boards, which leave out what it marks seen.
    _attention = Attention(widget.services.machines, widget.services.settings, widget.services.operations);
    final blocks = widget.services.blocks?.blocks;
    final panels = _blockPanels = blocks == null ? null : BlockPanels(blocks);
    _blockTasks = blocks == null || panels == null ? null : BlockTasks(blocks, panels);
    if (panels != null) _stopPanelNotices = widget.services.notifications.watchBlockPanels(panels, open: _openNeedsYou);
    _attention
      ..blockPanels = _blockPanels
      ..blockTasks = _blockTasks
      ..hostRuns = _hostRuns
      ..signInsNeeded = _signInsNeeded
      ..addListener(_storeMissingForgeTokens);
    _homeservers = HomeserverForwards(widget.services.settings);
    // One that cannot be raised is said under Needs you; the project's page says the address.
    _attention.homeservers = _homeservers;
    if (_organization case final organization?) {
      _attention.watchOrganization(organization, _hostConnections);
      // *Needs you* may be the first place looked at, and says nothing of an organization not read.
      unawaited(organization.refresh());
    }
    // A person is never asked for the same token twice: what created the organization is the forge's access.
    _organization?.afterWrite = (change, input) {
      if (change == OrganizationChange.createOrganization && input['address'] != null) {
        unawaited(_forges.enterForgeOf(input['address']!));
      }
      // A project the organization no longer has is nowhere in a block either.
      if (change == OrganizationChange.removeProject && input['project'] != null) {
        widget.services.blocks?.projectGone(input['project']!);
        unawaited(_blocksForget(widget.services.machines.current, input['project']!));
      }
    };
    _homeservers.addListener(_homeserversChanged);
    _organization?.addListener(_homeserversChanged);
    // What a machine says of a project waiting for its token is said wherever the project is shown, asked once per
    // machine its Machine Admin is connected to.
    _organization?.addListener(_askHostsOnce);
    _hostConnections?.addListener(_askHostsOnce);
    _hostConnections?.listedOn = _listedOn;
    // What a host says it waits for is heard through its connection; the organization says whose host it is.
    _hostConnections?.addListener(_handOnDeclaredTokens);
    _organization?.addListener(_handOnDeclaredTokens);
    _hostConnections
      ?..handOnDeclared = _declaredHandOn.forWaits
      ..handOnStage = _declaredHandOn.stageOf
      ..handOnChanges = _declaredHandOn;
    _declaredHandOn.addListener(_homeserversChanged);
    _tokens.addListener(_homeserversChanged);
    _centralReleases.addListener(_homeserversChanged);
    if (_organization?.view case final view?) _hostConnections?.askOnce(view);
    // What was joined before is reachable again from the start, at the same port.
    unawaited(_homeservers.restore(widget.services.machines));
    // Which forges are set up is read now, asking none of them anything, so a project's menu can say
    // whether its repository's forge is one of them.
    unawaited(_forges.readList());
    // Closing the window is how the interface ends, so the forwards it raised end with it.
    _leaving = AppLifecycleListener(onExitRequested: _letGo);
    widget.services.shell.addListener(_moveKeyboard);
    widget.services.sessions.addListener(_moveKeyboard);
    widget.services.shell.addListener(_leaveTheSessionWithItsPage);
    widget.services.shell.addListener(_leaveTheSignInsWithTheirView);
    _workView.addListener(_leaveTheSessionWithItsPage);
    _workView.addListener(_moveKeyboard);
    widget.services.settings.addListener(_keepRefreshing);
    _keepRefreshing();
    _followTreeTool();
  }

  set _observedMachine(Machine? machine) => _watch.observed = machine;

  /// A start on [machine] refused because [agent] is not signed in there: its sign-in is offered under
  /// *Needs you*, asked of the machine as after a failed start, until the machine says it is signed in.
  bool _offerTheSignInAStartNeeded(Machine machine, FleetBackend on, String agent, String label) {
    if (!mounted || !widget.services.machines.all.contains(machine)) return false;
    return _signInsNeeded.need(machine.name, agent, () {
      final signIn = _signInOn(SigningIn(), machine);
      unawaited(signIn.ask(on, agent: agent, label: label));
      return signIn;
    });
  }

  /// [page] staying built beneath [start], where one is open.
  Widget _beneath(Widget? start, Widget page) => BeneathTheStart(start: start, page: page);

  void _machineChanged() => _watch.machineChanged();

  void _checkOrganizationPlace() => _watch.checkOrganizationPlace();

  void _followTreeTool() => _watch.followTreeTool();

  Future<void> _readMachineSection(Machine machine, MachineSection section) =>
      _watch.readMachineSection(machine, section);

  void _keepRefreshing() => _refresh.keepRefreshing();

  int get _organizationPageRefresh => _refresh.organizationPageRefresh;

  /// Asks every answering machine again. Only the one open says so, and only when asked by hand.
  Future<void> _refreshAll({bool quietly = false}) => _refresh.refreshAll(quietly: quietly);

  late final _forgeTrust = ForgeTrustAsking((host) => trustOrganizationForge(context, host));

  /// The blocks' panels and what they say of tasks, read by this frame; null in a window without blocks.
  late final BlockPanels? _blockPanels;
  late final BlockTasks? _blockTasks;
  VoidCallback? _stopPanelNotices;

  /// The panel Needs you is asked to show, until it did.
  final _needsYouLead = ValueNotifier<String?>(null);

  /// Opens Needs you, at the row [row] where one is given.
  void _openNeedsYou(String? row) {
    if (!mounted || !_beforeNavigation(Section.attention, () => _openNeedsYou(row))) return;
    _needsYouLead.value = row;
    widget.services.shell.goTo(Section.attention);
  }

  void _blocksSaid() {
    if (mounted) setState(() {});
  }

  Listenable? _blockRowsChanged;

  void _openBlockRows() {
    if (!mounted) return;
    widget.services.shell.openAtStart(_blocks?.openAtStart ?? const []);
    _revealTheBlocksRow();
  }

  /// Unfolds what the row of a block's place newly opened stands under, once it has a row.
  void _revealTheBlocksRow() => _blockNavigation.revealTheBlocksRow();

  late final _blocks = switch (widget.services.blocks) {
    final blocks? => BlockShell(blocks, widget.services.machines, widget.services.settings),
    null => null,
  };

  late final _blockNavigation = BlockNavigation(
    shell: () => widget.services.shell,
    hasBlocks: () => _blocks != null,
    asksToLeave: (place) => _blocks?.asksToLeave(place) ?? false,
    mayLeave: (place) => _blocks!.mayLeave(context, place),
    mayClose: () => _blocks!.mayClose(context),
    askToLeaveAnyway: ({required closing}) => askToLeaveAnyway(context, closing: closing),
    rowsAbove: (place) => switch (_blocks) {
      final blocks? => blocks.rowsAbove(blocks.rowPlace(place)),
      null => null,
    },
    open: () => mounted,
  );

  /// Asks the block whose page is shown before anything but another place of it takes its place.
  bool _beforeNavigation(Section destination, VoidCallback resume, {String? block}) =>
      _blockNavigation.beforeNavigation(destination, resume, block: block);

  /// Stops setup still renting, preserves remote work, and releases this window's forwards.
  Future<AppExitResponse> _letGo() async {
    final leaves = await WindowLeaving(widget.services.machines).letGo(
      confirmBlocks: _blockNavigation.confirmBlocks,
      confirmQuit: (running, waiting) => confirmQuit(
        context,
        running: running,
        waiting: waiting,
        preparing: _hostRuns.preparing.map((run) => run.project).toList(),
        continuingSetup: [
          for (final run in _hostRuns.preparing)
            if (run.running && !run.session.renting) run.project,
        ],
        keepingIdentities: _hostRuns.keepingIdentities,
        onLeave: _hostRuns.leave,
      ),
      letGoOfTheForwards: letGoOfTheForwards,
      stillThere: () => mounted,
    );
    return leaves ? AppExitResponse.exit : AppExitResponse.cancel;
  }

  late final _keyboardHome = KeyboardHome(
    open: () => mounted,
    // A session on screen holds the keyboard as much as anything opened over the frame.
    anythingOpen: () => widget.services.shell.anythingOpen || (widget.services.sessions.any && _runningIsShown),
    afterTheFrame: (run) => WidgetsBinding.instance.addPostFrameCallback((_) => run()),
    focusOpened: _openedFocus.requestFocus,
    frameHasFocus: () => _frameFocus.hasFocus,
    focusFrame: _frameFocus.requestFocus,
  );

  void _moveKeyboard() => _keyboardHome.move();

  Machine? get _machinePlaceOwner {
    final place = widget.services.shell.place;
    final machine = place.machine;
    return place.section == Section.machine &&
            machine != null &&
            widget.services.machines.all.contains(machine) &&
            !_hostRuns.preparing.any((run) => run.name == machine.name)
        ? machine
        : null;
  }

  /// The commands; those of blocks, of which there may be thousands, only where [ofBlocks] asks.
  List<Command> _commands({bool ofBlocks = false}) => _commandBuilder.all(ofBlocks: ofBlocks);

  String? _itemScopeProblem(Command command) => _commandBuilder.itemScopeProblem(command);

  /// Builds the commands of this moment: what they read is true when asked, and their actions call this shell's flows.
  ShellCommands get _commandBuilder => ShellCommands(
    ports: _commandPorts,
    machines: widget.services.machines,
    settings: widget.services.settings,
    shell: widget.services.shell,
    operations: widget.services.operations,
    notifications: widget.services.notifications,
    templates: widget.services.templates,
    hostRuns: _hostRuns,
    runs: _runs,
    signInsAfterAFailedStart: _signInsAfterAFailedStart,
    organization: _organization,
    centralReleases: _centralReleases,
  );

  /// Shows the work list searched for [project], whose own work it shows.
  void _showTheWorkOf(String project) {
    _workView.showList(searchFor: project == defaultProject ? WorkRow.projectOf(null) : project);
    widget.services.shell.goTo(Section.work);
  }

  /// Runs [command], which stores a central token, in a terminal on [machine]; nothing here keeps the token.
  void _storeCentralToken({
    required Machine machine,
    required String title,
    required String explanation,
    required List<String> command,
  }) => unawaited(
    runInATerminal(
      context,
      title: title,
      explanation: explanation,
      machine: machine,
      command: command,
      open: widget.services.sessions.openTerminal,
    ),
  );

  /// The flows a command's action calls: each reads this window when called, so one set serves its whole life.
  late final ShellCommandPorts _commandPorts = ShellCommandPorts(
    machinePlaceOwner: () => _machinePlaceOwner,
    pageMachine: _pageMachine,
    blockCommands: () => _blocks?.commands ?? const <Command>[],
    blockLogFiles: () => _blocks?.logFiles ?? const <(String, String)>[],
    organizationFactsCommands: _organizationFactsCommands,
    chooseTreePlace: _chooseTreePlace,
    openTheLog: _openTheLog,
    tellTheBlocksLevel: _tellTheBlocksLevel,
    waitWhyNot: _waitWhyNot,
    restartTheRun: _restartTheRun,
    toolsFor: _toolsFor,
    vault: () => _vault,
    refreshMachine: _refreshMachine,
    unlockMachine: _unlockMachine,
    unlockFor: _unlockFor,
    takeDown: _takeDown,
    giveUpHost: _giveUpHost,
    openHostRun: _openHostRun,
    openTheTakeDownDialog: _openTheTakeDownDialog,
    actOn: _actOn,
    openFinder: _openFinder,
    checkWorkCanStart: _checkWorkCanStart,
    askToRemove: _askToRemove,
    askWhichLog: _askWhichLog,
    openSession: _openSession,
    openWork: _openWork,
    continueTheWork: _continueTheWork,
    recreate: _recreate,
    nameTheWork: _nameTheWork,
    widenTheWork: _widenTheWork,
    enforceOnTheWork: _enforceOnTheWork,
    narrowTheWork: _narrowTheWork,
    talkForTheWork: _talkForTheWork,
    roomOfTheWork: _roomOfTheWork,
    tellTheWork: _tellTheWork,
    handInTo: _handInTo,
    takeBackFrom: _takeBackFrom,
    refreshFromItsSource: _refreshFromItsSource,
    certifyAgain: _certifyAgain,
    openTheGate: _openTheGate,
    openEgress: _openEgress,
    removeWhatWasBuilt: _removeWhatWasBuilt,
    whyNoRemoval: _whyNoRemoval,
    clearTheProject: _clearTheProject,
    startTheAgents: _startTheAgents,
    checkTheMachine: _checkTheMachine,
    startThenCheck: _startThenCheck,
    showTheProviders: _showTheProviders,
    prepareTheProject: _prepareTheProject,
    showTheForges: _showTheForges,
    showTheBackups: _showTheBackups,
    syncTheUpstream: _syncTheUpstream,
    startWork: _startWork,
    startInDefault: _startInDefault,
    showTheMessages: _showTheMessages,
    openItsForge: _openItsForge,
    itsForgeIsMissing: _itsForgeIsMissing,
    showTheDefault: _showTheDefault,
    showAgents: _showAgents,
    showTheVault: _showTheVault,
    showConnections: _showConnections,
    showDestinations: _showDestinations,
    startFromTemplate: _startFromTemplate,
    stopEverything: _stopEverything,
    stopEverywhere: _stopEverywhere,
    addAMachine: () => _addAMachine(),
    openPrepare: _openPrepare,
    startTheDaemon: _startTheDaemon,
    stopTheDaemon: _stopTheDaemon,
    forget: _forget,
    clearTheMachine: _clearTheMachine,
    showAbout: _showAbout,
    refreshAll: _refreshAll,
    actOnTheVault: _actOnTheVault,
    askKeepResolved: _askKeepResolved,
    askTheWorkUser: _askTheWorkUser,
    addAUser: _addAUser,
    makeTheVault: _makeTheVault,
    notWatchedYet: _notWatchedYet,
    openPageProject: _openPageProject,
    giveTokenFor: _giveTokenFor,
    showTheWorkOf: _showTheWorkOf,
    heardFrom: _heardFrom,
    onTheOrganizationsPage: _onTheOrganizationsPage,
    bringToCentral: _bringToCentral,
    storeCentralToken: _storeCentralToken,
  );

  /// Tells every block the level the person chose, and says where one keeps another.
  Future<void> _tellTheBlocksLevel(LogLevel level) async {
    for (final words in await _blocks?.chooseLevel(WindowBlockHost.levelOf(level)) ?? const <String>[]) {
      if (mounted) _sayEverywhere(words);
    }
  }

  /// Opens a log and says what came of it where every page shows it, since not every page has a status line.
  Future<void> _openTheLog(String what, String? path) async {
    final words = await openTheLog(what, path);
    if (mounted) _sayEverywhere(words);
  }

  void _sayEverywhere(String words) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          key: const Key('log-said'),
          content: Text(words),
          duration: const Duration(seconds: 10),
          showCloseIcon: true,
        ),
      );
  }

  Command _restartCommand(UnattendedRun run) => _commandBuilder.restartCommand(run);

  Future<void> _restartTheRun(UnattendedRun run) async {
    final task = run.task;
    final project = run.configuration;
    final fleet = run.fleet;
    if (task == null || project == null || fleet == null || !_restartCommand(run).available) return;
    widget.services.machines.select(run.machine);
    fleet.selectProject(project.name);
    widget.services.starting.publishedHostKeys = _publishedHostKeys;
    widget.services.starting.runningElsewhere = _runningElsewhere(project.name);
    unawaited(widget.services.starting.restartFrom(fleet.backend, project, task));
    await _offerToStart();
  }

  List<Command> _machineMenu({Machine? on}) => _commandBuilder.machineMenu(on: on);

  Future<void> _refreshMachine(Machine machine) async {
    if (!mounted || !widget.services.machines.all.contains(machine)) return;
    final fleet = widget.services.machines.watching(machine);
    if (fleet == null) return _notWatchedYet(machine);
    final tools = _toolsFor(machine);
    await fleet.refresh();
    if (!_stillWatching(machine, tools) || fleet.reachability != Reachability.connected) return;
    await tools.run(() => tools.vault.lookAt(fleet.backend, machine.name));
  }

  Command _machinePanic(Machine machine) => _commandBuilder.machinePanic(machine);

  Widget _vaultButtonsFor(Machine machine, FleetModel fleet, Vault vault) => MachineVaultButtons(
    machine: machine,
    fleet: fleet,
    vault: vault,
    actOnTheVault: (act, on) => _actOnTheVault(act, on: on),
    unlock: _unlockMachine,
    make: (on) => _makeTheVault(on: on),
  );

  List<Command> _hostCommands(Machine machine) => _commandBuilder.hostCommands(machine);

  List<Command> _preparationCommands(HostPreparation run) => _commandBuilder.preparationCommands(run);

  /// Asks to take Porelo off the machine [project] names, or, from [fromTheCard], off the one only its card names.
  Future<void> _openTheTakeDownDialog({required String project, HostUpRecord? fromTheCard}) => openHostTakeDownDialog(
    context,
    project: project,
    machines: widget.services.machines,
    settings: widget.services.settings,
    hostRuns: _hostRuns,
    fromTheCard: fromTheCard,
    readHostProgress: _readHostProgress,
    openTerminal: widget.services.sessions.openTerminal,
    removeFromOrganization: _removeFromOrganization,
  );

  /// Gives [host] up for good in a terminal of this computer, and says what came of it with each key.
  Future<void> _giveUpHost(String host) => giveHostUp(
    context,
    host: host,
    // Read afresh: a link is a button only on the forge the organization names now.
    centralForge: () async => (await _organization?.source.read())?.address,
    openLink: (link) => unawaited(desk.open('$link')),
    open: widget.services.sessions.openTerminal,
    begin: () => _hostRuns.beginGiveUp(host),
    done: (outcome) => _hostRuns.endGiveUp(host, allGone: outcome.allGone),
  );

  /// What is done to a machine from its page or menu, asked of the use cases through this window.
  late final MachineActs _machineActs = MachineActs(
    machines: widget.services.machines,
    stopping: widget.services.stopping,
    actions: () => _machineActions,
    toolsFor: _toolsFor,
    stillWatching: _stillWatching,
    notWatchedYet: _notWatchedYet,
    open: () => mounted,
    afterTheFrame: (run) => WidgetsBinding.instance.addPostFrameCallback((_) => run()),
  );

  /// What is done to the selected project of the machine acted on, and to its work.
  late final ProjectActs _projectActs = ProjectActs(
    machines: widget.services.machines,
    deleting: widget.services.deleting,
    backups: widget.services.backups,
    operations: widget.services.operations,
    fleet: () => _fleet,
    notWatchedYet: _notWatchedYet,
    open: () => mounted,
    organization: () => _organization,
    forges: () => _forges,
    blocksForget: _blocksForget,
    openOperation: widget.services.shell.openOperation,
    goToMachines: () => widget.services.shell.goTo(Section.machines),
  );

  /// The organization's pages, drawn from what this window holds and acting through it.
  late final OrganizationPages _organizationPages = OrganizationPages(
    settings: widget.services.settings,
    machines: widget.services.machines,
    notifications: widget.services.notifications,
    attention: _attention,
    identity: widget.services.identity,
    connections: _hostConnections,
    hostRuns: _hostRuns,
    keys: _keys,
    giveToken: _giveHostToken,
    tokenBusy: _tokens.busy,
    openPageProject: _openPageProject,
    openPageMachine: _openPageMachine,
    pageProjectCommands: _pageProjectCommands,
    waitWords: _waitWords,
    onPrepare: () => _prepareThisMachine,
    preparing: _preparingFor,
    onProtocol: _openHostRun,
    prepareMachine: () => _commands().where((command) => command.id == 'host.prepare' && command.visible).firstOrNull,
    takeOff: _takeOffCommand,
    chooseTreePlace: _chooseTreePlace,
  );

  Future<void> _takeDown(Machine machine) => _projectActs.takeDown(
    machine,
    openDialog: (project) => openHostTakeDownDialog(
      context,
      project: project,
      machines: widget.services.machines,
      settings: widget.services.settings,
      hostRuns: _hostRuns,
      readHostProgress: _readHostProgress,
      openTerminal: widget.services.sessions.openTerminal,
      removeFromOrganization: _removeFromOrganization,
    ),
  );

  /// What a confirmed take-down asks of the organization, wherever it was opened: its machine off the list.
  Future<String?> Function(String host)? get _removeFromOrganization => switch (_organization) {
    final organization? => (host) => organization.write(OrganizationChange.removeHost, {'host': host}),
    null => null,
  };

  Future<HostProgress> _readHostProgress(String host) async {
    final connections = _hostConnections;
    if (connections == null || !connections.connected(host)) {
      throw const OrganizationRefused('The machine is not connected.');
    }
    return connections.progress(host);
  }

  Command _takeOffCommand(OrganizationHost host) => _commandBuilder.takeOffCommand(host);

  List<Command> _tileActions(Tile tile) => _commandBuilder.tileActions(tile);

  /// Makes a tile's machine and work the ones being acted on, **and changes nothing about where
  /// somebody is**: acting on work from Running leaves Running on screen, and from a project that
  /// project. Reported: a session opened from Running and put away came
  /// back to the work's project, because acting narrowed to it.
  void _actOn(Tile tile) {
    widget.services.machines.select(tile.machine);
    final task = tile.task;
    if (task != null) tile.fleet.selectTask(task.name);
  }

  /// The project [work] belongs to, as this machine lists it, without selecting it.
  ProjectOnScreen? _projectOf(Task work) =>
      _fleet?.projects.where((project) => project.name == work.project).firstOrNull;

  /// Goes to where a tile's work lives: its machine, its project, the work itself.
  void _select(Tile tile) {
    widget.services.machines.select(tile.machine);
    final task = tile.task;
    if (task == null) return;
    if (tile.fleet.selectedTask?.name == task.name) return;
    tile.fleet
      ..selectProject(task.project)
      ..selectTask(task.name);
  }

  /// Goes from what needs a person to where the tile's work lives.
  void _goToWork(Tile tile) {
    _select(tile);
    final name = tile.task?.name;
    _workView.showList(unfold: name == null ? null : WorkView.placeOf(tile.machine.name, name));
    widget.services.shell.goTo(Section.work);
  }

  /// Opens what is waiting at a project's gate: [work]'s own, or the selected project's.
  Future<void> _openTheGate([Task? work]) async {
    final fleet = _fleet;
    if (fleet == null) return _notWatchedYet();
    final project = (work == null ? fleet.selectedProject : _projectOf(work))?.project;
    if (project == null) return;
    widget.services.shell.openGate();
    await widget.services.gate.lookAt(fleet.backend, project);
  }

  /// Clears the selected project from the machine, and the machine's keys for it at the forge.
  Future<void> _clearTheProject() => _projectActs.clearTheProject(
    openClearing: (fleet, project) => openClearing(
      context,
      MachineClearing(fleet.backend, _forges, machineName: widget.services.machines.current.name, project: project),
    ),
  );

  Future<void> _openHostRun(HostPreparation run) => openHostRunDialog(
    context,
    run: run,
    hostRuns: _hostRuns,
    machines: widget.services.machines,
    settings: widget.services.settings,
    openTerminal: widget.services.sessions.openTerminal,
    onEnterKeyAgain: (run) => unawaited(_prepareOnce(startingOver: run)),
  );

  /// Clears the machine and removes its trusted message signer from its projects.
  Future<void> _clearTheMachine({Machine? on}) async {
    final machine = on ?? widget.services.machines.current;
    if (!mounted || !widget.services.machines.all.contains(machine)) return;
    final fleet = widget.services.machines.watching(machine);
    if (fleet == null) return _notWatchedYet(machine);
    await openClearing(context, MachineClearing(fleet.backend, _forges, machineName: machine.name));
    if (mounted && widget.services.machines.all.contains(machine)) unawaited(fleet.refresh(quietly: true));
  }

  /// Why [project] cannot be removed here, or null where Porelo lists it as registered here alone.
  String? _whyNoRemoval(Machine machine, String project) => !machine.isThisComputer
      // `project list` answers for this computer alone, and an equal name elsewhere says nothing of that project.
      ? 'Porelo on this computer cannot say whose a project on ${machine.name} is.'
      : _organization?.whyNoRemoval(project) ??
            (_organization == null ? 'Porelo cannot be asked here whose it is.' : null);

  /// Asks what removing what Porelo built for this project would take, then offers to do it.
  ///
  /// **Nothing is removed by opening this.** The preview is a call with `dryRun`, and what it
  /// lists is what somebody agrees to — the sentence above the button is not.
  Future<void> _removeWhatWasBuilt() async {
    final fleet = _fleet;
    if (fleet == null) return _notWatchedYet();
    final project = fleet.selectedProject;
    if (project == null) return;
    await _previewProjectRemoval(fleet, project.name);
  }

  Future<void> _previewProjectRemoval(FleetModel fleet, String project) => _projectActs.previewProjectRemoval(
    fleet,
    project,
    openDialog: (deleting, onRemove) => openProjectDeletion(context, deleting: deleting, onRemove: onRemove),
  );

  /// Tells the building blocks that [project] on [machine] is gone, and says what each answers.
  Future<void> _blocksForget(Machine machine, String project) async {
    for (final words in await _blocks?.forget(machine.name, project) ?? const <String>[]) {
      if (mounted) _say(words, on: machine);
    }
  }

  /// Asks whether this machine can run anything, and shows what it said. Asked, never polled.
  Future<void> _checkTheMachine({Machine? on}) async {
    _goToMachineSection(MachineSection.health, on: on);
  }

  /// The person's forge login: the one the app was given, or the token this instance was started with, otherwise the
  /// platform's own keychain.
  late final ForgeConnection _forges =
      widget.services.forges ??
      ForgeConnection(
        EnvironmentForgeTokens(desk.environment, PlatformForgeTokens()),
        entries: ForgesInSettings(widget.services.settings),
        openTerminal: widget.services.sessions.openTerminal,
      );

  /// Makes the forges set up here known to every watched machine whose list of work was read.
  late final ForgeRecords _forgeRecords = ForgeRecords(
    forges: _forges,
    machines: () => [
      for (final machine in widget.services.machines.all)
        if (widget.services.machines.watching(machine) case final fleet? when fleet.listRead)
          (name: machine.name, backend: fleet.backend),
    ],
  );

  /// The names of the machines watched now.
  List<String> get _watchedNames => [
    for (final machine in widget.services.machines.all)
      if (widget.services.machines.watching(machine) != null) machine.name,
  ];

  /// The repositories this machine works on in the Default project, in `default`, and the projects asked
  /// again once it is put away: a repository added there is what lets work start in default.
  Future<void> _showTheDefault() async {
    await _askTheDefault();
    if (mounted) await _fleet?.refresh(quietly: true);
  }

  /// Starts work in `default`: a repository named, or one worked on before, and work started on it.
  Future<void> _startInDefault() => _askTheDefault(
    onStartWork: (repository, checkout) => _startWorkIn(defaultProject, repository: repository, checkout: checkout),
  );

  Future<void> _askTheDefault({Future<void> Function(String repository, CheckoutHere? checkout)? onStartWork}) =>
      askTheDefaultProject(
        context,
        machines: widget.services.machines,
        fleet: _fleet,
        notWatchedYet: _notWatchedYet,
        forges: _forges,
        usedBy: _usedBy,
        startProject: _startWorkIn,
        onStartWork: onStartWork,
      );

  /// [project]'s address as last read, empty where none is known: it then matches no forge.
  ///
  /// Called while the forge pages are drawn; [Organization.addressOf] reads each project once, one at a time.
  String _addressOf(String project) =>
      project == defaultProject ? '' : _organization?.addressOf(project)?.address ?? '';

  /// Why [project]'s forge cannot be opened from here, or null where it can, or where pressing it will find out.
  ///
  /// Only the selected project's address is read for this: every row's menu is built on every frame.
  String? _itsForgeIsMissing([ProjectOnScreen? project]) {
    final name = (project ?? _fleet?.selectedProject)?.name;
    if (name == null) return null;
    if (name == defaultProject) return 'it has no repository of its own';
    final organization = _organization;
    if (organization == null) return 'its address cannot be asked for here';
    final known = organization.addressOf(name, ask: name == _fleet?.selectedProject?.name);
    return known == null ? null : _whyNoForgeFor(known);
  }

  /// Why [known] leads to no forge set up here, or null where it leads to one.
  String? _whyNoForgeFor(KnownAddress known) => ProjectForge(_forges).whyNoForgeFor(known);

  /// The selected project at its forge and on this machine: changes waiting here.
  Future<void> _openItsForge() => _projectActs.openItsForge(show: (binding) => showProjectForge(context, binding));

  /// [of]'s conversation, or the selected project's: where it is, whether it can carry messages, and joining it.
  Future<void> _showTheMessages({ProjectOnScreen? of}) => showTheMessagesOf(
    context,
    currentFleet: () => _fleet,
    machines: widget.services.machines,
    organization: _organization,
    forwards: _homeservers,
    settings: widget.services.settings,
    notWatchedYet: _notWatchedYet,
    of: of,
  );

  /// Shows what has been backed up of the selected project.
  ///
  /// [repository] is one of the project's; without one, the project's own.
  Future<void> _showTheBackups({String? repository}) async {
    final fleet = _fleet;
    if (fleet == null) return _notWatchedYet();
    final project = fleet.selectedProject;
    if (project == null) return;
    widget.services.shell.openBackups();
    await widget.services.backups.look(fleet.backend, project.name, repository: repository);
  }

  /// Restores the mirror from the backup being considered, and says what that did.
  Future<void> _restoreTheMirror({required bool force, Machine? on}) async {
    final fleet = widget.services.machines.watching(on ?? widget.services.machines.current);
    if (fleet == null) return _notWatchedYet(on ?? widget.services.machines.current);
    await widget.services.backups.restore(fleet.backend, force: force);
    final said = widget.services.backups.restoreWords;
    if (said.isNotEmpty) fleet.say(said);
  }

  /// Asks the upstream how far behind this project is, now.
  ///
  /// [repository] is one of the project's; without one, the project's own.
  Future<void> _syncTheUpstream({String? repository}) => _projectActs.syncTheUpstream(repository: repository);

  /// Removes the backup being considered, and says what that did.
  Future<void> _removeTheBackup({Machine? on}) async {
    final fleet = widget.services.machines.watching(on ?? widget.services.machines.current);
    if (fleet == null) return _notWatchedYet(on ?? widget.services.machines.current);
    await widget.services.backups.remove(fleet.backend);
    final said = widget.services.backups.words;
    if (said.isNotEmpty) fleet.say(said);
  }

  /// Shows how the current machine connects out.
  Future<void> _showConnections({Machine? on}) async {
    _goToMachineSection(MachineSection.credentials, on: on);
  }

  void _showDestinations({Machine? on}) {
    final machine = on ?? widget.services.machines.current;
    _goToMachineSection(MachineSection.credentials, on: machine);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final there = _destinationCards[machine]?.currentContext;
      if (there != null && there.mounted) unawaited(Scrollable.ensureVisible(there));
    });
  }

  /// Asks step by step what to declare, declares it, and brings its value to the machine the way
  /// the wizard settled on. What stays on the view afterwards is the way to try the value again.
  Future<void> _addAConnection({Machine? on}) => _machineActs.addAConnection(
    on: on,
    ask: (machine, fleet, tools, check) => askForAConnection(
      context,
      adapters: tools.connections.adapters,
      keys: fleet.backend.sshKeys,
      check: check,
      pick: widget.services.pickAFile,
      keysAt: widget.services.machines.setup.sshDirectory,
      makeTheVault: makeCommandFor(machine) != null ? () => _makeTheVault(on: machine) : null,
      openTheVault: unlockCommandFor(machine) != null ? () => _unlockMachine(machine) : null,
    ),
  );

  /// Stores the declared value by typing it into a terminal on the machine, then reads again.
  Future<void> _storeInATerminal({Machine? on}) => _machineActs.storeInATerminal(on: on);

  /// Sends a key to the declared store command on its standard input: a file of this computer's,
  /// read at the moment it is sent, or what was pasted. Answers why nothing was stored, or null once it was.
  Future<String?> _sendAKey({String? file, String? pasted, Machine? on}) =>
      _machineActs.sendAKey(file: file, pasted: pasted, on: on);

  /// Makes the current machine's vault by a passphrase chosen in a terminal there, then asks the
  /// machine whether it is there — the terminal's exit code is not the verdict.
  Future<void> _makeTheVault({Machine? on}) => _machineActs.makeTheVault(on: on);

  /// Grants what [credential] names, then asks the vault again: the grant is kept there.
  Future<void> _grant(Credential credential, {Machine? on}) =>
      _machineActs.grant(credential, on: on, grant: (granting) => showGranting(context, granting));

  VoidCallback? _unlockFor(Machine machine) =>
      unlockCommandFor(machine) == null ? null : () => unawaited(_unlockMachine(machine));

  Future<void> _unlockMachine(Machine machine) => _machineActs.unlock(
    machine,
    unlockInATerminal: (machine, command) =>
        unlockInATerminal(context, machine: machine, command: command, open: widget.services.sessions.openTerminal),
  );

  Future<void> _askKeepResolved() async {
    final minutes = await askKeepResolved(context, widget.services.settings);
    if (mounted && minutes != null) await widget.services.settings.setKeepResolvedMinutes(minutes);
  }

  /// The forges set up on this computer.
  void _showTheForges() => widget.services.shell.goTo(Section.forges);

  /// Opens [entry]'s repositories as a page.
  Future<void> _openTheForge(ForgeEntry entry) async {
    widget.services.shell.goTo(Section.forge);
    if (_forges.current?.id != entry.id || !_forges.connected) await _forges.choose(entry);
  }

  /// The organization this computer reads, kept while the shell lives so that its last list outlives the page.
  /// The host whose page is open under *Machines*, where this computer reads an organization.
  String? _organizationHost;

  /// The exact list to return to after opening an organization machine.
  ShellPlace? _organizationHostFrom;

  /// The exact list to return to after opening an organization project.
  ShellPlace? _organizationProjectFrom;

  late final Organization? _organization = widget.services.organizationSource == null
      ? null
      : (Organization(widget.services.organizationSource!)
          // Only the real organization asks this computer's vault: a stand-in's refusals are no vault's.
          ..thisComputersVaultShut = widget.services.organizationSource is PoreloOrganizationSource
              ? isThisComputersVaultShut
              : null
          ..openThisComputersVault = (() => _unlockMachine(Machine.local())));

  late final HostConnections? _hostConnections =
      widget.services.hostConnections ??
      (_organization == null ? null : widget.services.connectionsFor?.call(_organization));

  /// The project whose page is open under *Projects*, where this computer reads an organization.
  String? _organizationProject;

  /// A person's own projects, and one's page, read from the organization.
  Widget _organizationProjects(Organization organization) => _organizationPages.projects(
    organization,
    project: _organizationProject,
    refresh: _organizationPageRefresh,
    path: _organizationDetailPath(
      _organizationProjectFrom,
      const ShellPlace(Section.projects),
      _backFromOrganizationProject,
    ),
    onProject: (name) => setState(() {
      _organizationProjectFrom = const ShellPlace(Section.projects);
      _organizationProject = name;
    }),
    onBack: _backFromOrganizationProject,
    showHostOnMachines: (host) {
      setState(() {
        _organizationHostFrom = const ShellPlace(Section.projects);
        _organizationHost = host;
      });
      widget.services.shell.goTo(Section.machines);
    },
  );

  /// The organization's people, projects, hosts and owners.
  /// A person's key commands, run through the terminal.
  late final _keys = KeyCommands(receipts: SettingsReceipts(widget.services.settings));

  Widget _organizationPage() {
    final organization = _organization;
    return _opened() ??
        (organization == null
            ? const SizedBox.shrink()
            : _organizationPages.page(
                organization,
                place: widget.services.shell.place,
                openProject: (name, from) {
                  setState(() {
                    _organizationProjectFrom = from;
                    _organizationProject = name;
                  });
                  widget.services.shell.goTo(Section.projects);
                },
                showHostOnMachines: (host, from) {
                  setState(() {
                    _organizationHostFrom = from;
                    _organizationHost = host;
                  });
                  widget.services.shell.goTo(Section.machines);
                },
              ));
  }

  /// The selected machine's vault, where a forge's token is stored.
  ForgeTokenVault get _forgeTokenVault => forgeTokenVaultOf(
    machines: widget.services.machines,
    fleet: _fleet,
    open: widget.services.sessions.openTerminal,
    toolsFor: _toolsFor,
    stillWatching: _stillWatching,
  );

  /// The credentials the machine shown holds, read with its vault; another machine's never.
  List<CredentialRecord> get _heldConnections => _vault.about == widget.services.machines.current.name
      ? _vault.state?.records ?? const <CredentialRecord>[]
      : const <CredentialRecord>[];

  /// Every forge set up here, as a page beside Machines and Projects. The machine's vault is read for it too, since
  /// the forges it already holds are listed from it.
  Widget _forgesPage() {
    _keepTheVaultButtonTrue(widget.services.machines.current, _fleet);
    return _forgesPageItself();
  }

  Widget _forgesPageItself() =>
      _opened() ??
      forgesPageOf(
        settings: widget.services.settings,
        machines: widget.services.machines,
        vault: _vault,
        forges: _forges,
        records: _forgeRecords,
        organization: _organization,
        usedBy: _usedBy,
        keyCheck: widget.services.forgeKeyCheck,
        tokenVault: () => _forgeTokenVault,
        openMachine: _openPageMachine,
        openForge: (entry) => unawaited(_openTheForge(entry)),
      );

  /// One forge's repositories, as a page.
  Widget _forgePage() =>
      _opened() ??
      forgePageOf(
        settings: widget.services.settings,
        machines: widget.services.machines,
        records: _forgeRecords,
        forges: _forges,
        addressOf: _addressOf,
        usedBy: _usedBy,
        tokenVault: () => _forgeTokenVault,
        goBack: () => widget.services.shell.goTo(Section.forges),
        openMachine: _openPageMachine,
        openProject: (entry, fullName) => unawaited(
          openProjectOfRepository(
            context,
            entry,
            fullName,
            machines: widget.services.machines,
            addressOf: _addressOf,
            openPageProject: _openPageProject,
          ),
        ),
        startInDefault: _startInDefault,
        startWorkIn: _startWorkIn,
      );

  /// The repositories of the watched machines' projects on [entry]'s forge: what keys
  /// were given there, which removing the entry would leave without a way to take them off.
  List<String> _usedBy(ForgeEntry entry) => <String>{
    for (final machine in widget.services.machines.all)
      for (final project in widget.services.machines.watching(machine)?.projects ?? const <ProjectOnScreen>[])
        for (final url in <String>[
          _addressOf(project.name),
          for (final each in project.project.repositoryStates) each.upstream,
        ])
          if (hostOf(url) == entry.address) ?fullNameOf(url),
  }.toList()..sort();

  /// Builds a project's environment without starting anything, at a depth somebody chooses.
  Future<void> _prepareTheProject() => _projectActs.prepareTheProject(
    askDepth: (project) async => (await askHowMuchToBuild(context, project: project))?.name,
  );

  /// Shows what this machine can authenticate against, and where each credential belongs.
  Future<void> _showTheProviders({Machine? on}) async {
    final machine = on ?? widget.services.machines.current;
    _goToMachineSection(MachineSection.agents, on: machine);
    WidgetsBinding.instance.addPostFrameCallback((_) => _revealProviders(machine));
  }

  /// Opens what the selected project's work may reach.
  ///
  /// With [repository], what that repository adds on top of what every repository gets.
  Future<void> _openEgress({String? repository}) async {
    final fleet = _fleet;
    if (fleet == null) return _notWatchedYet();
    final project = fleet.selectedProject?.project;
    if (project == null) return;
    widget.services.shell.openEgress();
    await widget.services.egress.lookAt(fleet.backend, project, repository: repository);
  }

  /// Gives a piece of work something to read by, or takes it away. Nothing about its identity
  /// moves.
  Future<void> _nameTheWork(Task task) =>
      _projectActs.nameTheWork(task, askCaption: (task) => askWhatItReadsAs(context, task: task));

  /// Opens the emergency stop for the machine being acted on, having first asked what it would
  /// stop. Agreeing is a second, separate act.
  Future<void> _stopEverything({Machine? on}) => _machineActs.stopEverything(
    on: on,
    openStop: (stopping, backend) =>
        openEmergencyStop(context, stopping: stopping, onStopEverything: () => stopping.stopEverything(backend)),
  );

  /// The same stop, on every machine at once.
  Future<void> _stopEverywhere() => openEmergencyStopEverywhere(
    context,
    machines: <String, FleetBackend>{
      for (final machine in widget.services.machines.all)
        if (widget.services.machines.watching(machine) case final fleet?) machine.name: fleet.backend,
    },
  );

  /// Shows what the vault holds, asked every time it is opened.
  Future<void> _showTheVault({Machine? on}) async {
    _goToMachineSection(MachineSection.vault, on: on);
  }

  /// Which machine, and in which state, the vault's button was last asked about.
  Map<Machine, Reachability> get _vaultAskedFor => _machineActs.vaultAskedFor;

  /// Asks the machine in the title about its store whenever it becomes the one shown or answers
  /// again, so the button beside the stop is never a guess.
  void _keepTheVaultButtonTrue(Machine machine, FleetModel? fleet) =>
      _machineActs.keepTheVaultButtonTrue(machine, fleet);

  /// Enrolls this device, opens the store with it, or shuts it: the button's act, or a menu's.
  Future<void> _actOnTheVault(VaultAct act, {Machine? on}) async {
    final machine = on ?? widget.services.machines.current;
    if (!mounted || !widget.services.machines.all.contains(machine)) return;
    final tools = _toolsFor(machine);
    final backend = widget.services.machines.watching(machine)?.backend;
    if (backend == null) return _notWatchedYet(machine);
    await showVaultAct(
      context,
      act,
      VaultActing(
        machine: machine,
        tools: tools,
        backend: backend,
        stillWatching: () => _stillWatching(machine, tools),
      ),
    );
  }

  /// Shows what agents this machine has, asked every time it is opened.
  Future<void> _showAgents({Machine? on}) async {
    _goToMachineSection(MachineSection.agents, on: on);
  }

  /// Stops watching the machine being acted on, and goes back to what needs a person.
  /// What forgetting a machine does, said before it is done.
  Future<void> _forget({Machine? on}) {
    final machine = on ?? widget.services.machines.current;
    return _machineActions.forget(
      machine,
      warns: MachineActions.warnsOnForgetting(machine, _organization?.view, widget.services.settings),
      asks: ForgetDialogs(context: () => context, hostCommands: _hostCommands, services: () => widget.services),
    );
  }

  /// Says what this is, what every machine it watches runs and what each block says of itself.
  void _showAbout() =>
      showAbout(context, version: _version, machines: widget.services.machines, blocksAbout: _blocks?.about);

  /// What a person does to start work, asking this window through what it is given.
  StartForm get _startForm => StartForm(
    machines: widget.services.machines,
    starting: widget.services.starting,
    templates: widget.services.templates,
    startingAgents: _startingAgents,
    signInsNeeded: _signInsNeeded,
    signInsAfterAFailedStart: _signInsAfterAFailedStart,
    actions: _machineActions,
    terminals: _startTerminals,
    operations: widget.services.operations,
    shell: widget.services.shell,
    toolsFor: _toolsFor,
    notWatchedYet: _notWatchedYet,
    say: _say,
    waitWhyNot: _waitWhyNot,
    publishedHostKeys: _publishedHostKeys,
    startInDefault: _startInDefault,
    projectOf: (task) => _projectOf(task)?.project,
    begin: (machine) => _starts.begin(machine),
    showForm: (handlers) => showTheStartForm(context, widget.services.starting, handlers),
    showAgents: (starting, {required onLogIn, required onStoreTheMissing}) =>
        openStartAgents(context, starting: starting, onLogIn: onLogIn, onStoreTheMissing: onStoreTheMissing),
    open: () => mounted,
  );

  /// Starts work from a recurring job somebody named.
  Future<void> _startFromTemplate(Template job) => _startForm.startFromTemplate(job);

  /// Starts work in the selected project.
  Future<void> _startWork({String? repository, VoidCallback? onChangeProject}) =>
      _startForm.startWork(repository: repository, onChangeProject: onChangeProject);

  /// The other machines where work of the project called [name] runs, as each last said.
  List<String> _runningElsewhere(String name) => _startForm.runningElsewhere(name);

  /// Starts work in [project] from a machine's page: taken first if need be. Answers why it cannot start, or null.
  Future<String?> _startFromTheMachinePage(String host, String project) => _workActions.startFromTheMachinePage(
    host,
    project,
    waitWhyNot: _waitWhyNot,
    startWorkIn: (project) => unawaited(_startWorkIn(project)),
  );

  /// Starts work in the project called [name], once the machine lists it: what binding a machine
  /// from a repository leads to.
  ///
  /// [notes] are what a checkout's plugins said, whose dialog has gone: said here, and with any reason it stops.
  Future<void> _startWorkIn(
    String name, {
    String? repository,
    List<String> notes = const <String>[],
    CheckoutHere? checkout,
  }) => _workActions.startWorkIn(
    name,
    repository: repository,
    notes: notes,
    checkout: checkout,
    say: _say,
    notWatchedYet: _notWatchedYet,
    waitWhyNot: _waitWhyNot,
    stillThere: () => mounted,
    publishedHostKeys: _publishedHostKeys,
    runningElsewhere: _runningElsewhere,
    offerWhatTheHostHas: _offerWhatTheHostHas,
    offerToStart: _offerToStart,
  );

  /// The use cases of work on the machine acted on, asking this window.
  WorkActions get _workActions =>
      WorkActions(machines: widget.services.machines, shell: widget.services.shell, starting: widget.services.starting);

  /// Continues a finished unattended run, with what it was asked to do last time in the box.
  Future<void> _continueTheWork([Task? work]) => _startForm.continueTheWork(work);

  /// The start form's terminals and the host's offer, asking and showing through this window.
  StartTerminals get _startTerminals => StartTerminals(
    machines: widget.services.machines,
    starting: widget.services.starting,
    terminal:
        ({
          required title,
          required explanation,
          required machine,
          required command,
          forwardsALoginReply = false,
          stillWorking,
          cancel,
          whatCameOfIt,
        }) => runInATerminal(
          context,
          title: title,
          explanation: explanation,
          machine: machine,
          command: command,
          open: widget.services.sessions.openTerminal,
          forwardsALoginReply: forwardsALoginReply,
          stillWorking: stillWorking ?? stillRunningWords,
          cancel: cancel ?? cancelItWords,
          whatCameOfIt: whatCameOfIt,
        ),
    grant: (granting) => showGranting(context, granting),
    openTheVault: (machine) => _actOnTheVault(VaultAct.open, on: machine),
    notWatchedYet: _notWatchedYet,
    open: () => mounted,
    hostConnections: () => _hostConnections,
    organization: () => _organization?.view,
  );

  /// Which repositories of [project] the start form offers, on an organization's machine.
  Future<void> _offerWhatTheHostHas(String project) => _startTerminals.offerWhatTheHostHas(project);

  /// Puts [signIn] on [machine], with its terminal there.
  SigningIn _signInOn(SigningIn signIn, Machine machine) => _startTerminals.signInOn(signIn, machine);

  /// Runs on [machine] the command it named for [missing], in a terminal there; answers whether it ended well.
  Future<bool> _storeOnTheHost(Machine machine, MissingCredential missing) =>
      _startTerminals.storeOnTheHost(machine, missing);

  /// Shows the form, on the machine it was opened on and no other, and lets go of its sign-in once it is closed.
  Future<void> _offerToStart({VoidCallback? onChangeProject}) =>
      _startForm.offerToStart(onChangeProject: onChangeProject);

  /// Leaves the waits on sign-ins of a machine no longer watched: their connections close, and the sign-ins go on
  /// on the machine.
  void _leaveTheSignInsOfForgottenMachines() => _startForm.leaveTheSignInsOfForgottenMachines();

  /// Opens the wizard that starts the agent each repository of [name] names, on the machine acted on.
  Future<void> _startTheAgents(String name) => _startForm.startTheAgents(name);

  /// Changes what running work does with a blocked connection. **It opens nothing.**
  Future<void> _enforceOnTheWork() => _runningWork.enforce();

  /// The room of [task]'s own project on this machine.
  void _roomOfTheWork(Task task) => _runningWork.room(task);

  /// Shows whom the work may talk to, on its own machine, where each peer is moderated and a
  /// person can write to one.
  void _talkForTheWork(Task task) => _runningWork.talk(task);

  /// Hands a file chosen on this computer to running work, in parts, and says what came of it.
  Future<void> _handInTo(Task task) => _runningWork.handIn(task);

  /// Brings [task]'s repository at the gate up to its source, and says what moved and whether its
  /// agent was told.
  Future<void> _refreshFromItsSource(Task task) => _runningWork.refreshFromItsSource(task);

  /// Certifies a task for another week, by the command line, which asks this computer's agent.
  Future<void> _certifyAgain(Task task) =>
      _workActions.certifyAgain(task, notWatchedYet: _notWatchedYet, stillThere: () => mounted);

  /// Takes back a file the work was handed, chosen from what it holds.
  Future<void> _takeBackFrom(Task task) => _runningWork.takeBack(task);

  /// A person's own words straight into the work's inbox, where its agent reads them.
  Future<void> _tellTheWork(Task task) => _runningWork.tell(task);

  /// Takes a name back from work that is already running, previewed every time.
  Future<void> _narrowTheWork() => _runningWork.narrow();

  /// Lets the selected work reach something it could not reach before.
  Future<void> _widenTheWork() => _runningWork.widen();

  /// Opens one waiting push, and reads what it contains.
  Future<void> _look(PendingPush push, {Machine? on}) => _runningWork.look(push, on: on);

  /// What a person does with running work, asking and showing through this window.
  RunningWork get _runningWork => RunningWork(
    machines: widget.services.machines,
    shell: widget.services.shell,
    gate: widget.services.gate,
    narrowing: widget.services.narrowing,
    widening: widget.services.widening,
    handing: _handing,
    handIns: _handIns,
    notWatchedYet: _notWatchedYet,
    open: () => mounted,
    pickAFile: widget.services.pickAFile,
    askHowToEnforce: (task) async => (await askHowToEnforce(context, task: task.name, now: task.clearance))?.name,
    whatEnforcementDid: whatEnforcementDid,
    showTheRoom: (project) => unawaited(_showTheMessages(of: project)),
    showPeers: ({required backend, required task, required mailboxes, required sameProject}) =>
        showPeers(context, backend: backend, task: task, mailboxes: mailboxes, sameProject: sameProject),
    askWhichFileToTakeBack: (task, files) => askWhichFileToTakeBack(context, task, files),
    askWordsForTheInbox: (task) => askWordsForTheInbox(context, task),
    showNarrowing: (narrowing, {required onConsider, required onApply}) =>
        openNarrowing(context, narrowing: narrowing, onConsider: onConsider, onApply: onApply),
    showWidening: (widening, {required onConsider, required onApply}) =>
        openWidening(context, widening: widening, onConsider: onConsider, onApply: onApply),
    terminal: _startTerminals.terminal,
    askToStartTheRefusedKeyCommand: (machine, command) => askToStartTheRefusedKeyCommand(context, machine, command),
  );

  late final _pushApprovalActs = PushApprovalActs(
    approval: () => PushApproval(
      gate: widget.services.gate,
      settings: widget.services.settings,
      machines: widget.services.machines,
    ),
    machines: () => widget.services.machines,
    gate: () => widget.services.gate,
    shell: () => widget.services.shell,
    forges: () => _forges,
    notWatchedYet: _notWatchedYet,
    say: _say,
    placeOwner: () => _machinePlaceOwner,
    askWhichBranch: (push, offered, first, {required upstream, required toOrigin}) => askWhichBranch(
      context,
      subject: push.subject,
      toOrigin: toOrigin,
      branches: offered?.branches ?? const <String>[],
      defaultBranch: offered?.defaultBranch,
      upstream: upstream,
      initialBranch: first.branch,
      branchSource: first.source,
      partlyRead: widget.services.gate.diffReadWords,
    ),
    askWhy: () => askWhyToDrop(context),
    open: () => mounted,
  );

  /// Forwards the push being judged, onto a branch somebody names.
  Future<void> _approve({Machine? on}) => _pushApprovalActs.approve(on: on);

  /// Keeps [key] for the refused forward's address, then forwards again onto the same branch.
  Future<void> _keepKey(SshKey key, {Machine? on}) => _pushApprovalActs.keepKey(key, on: on);

  /// Opens a terminal on the machine with what the refusal names to run, shown first and started only
  /// when the person says so; then reads the keys again.
  Future<void> _refusedKeyInATerminal({Machine? on}) => _runningWork.refusedKeyInATerminal(on: on);

  /// Whether [machine] is still the one this window shows the gate of, after an await.
  bool _stillShows(Machine machine) =>
      mounted &&
      widget.services.machines.all.contains(machine) &&
      (_machinePlaceOwner ?? widget.services.machines.current) == machine;

  /// The trial of the push judged at the gate, asking and showing through this window.
  PushTrials get _pushTrials => PushTrials(
    gate: widget.services.gate,
    settings: widget.services.settings,
    machines: widget.services.machines,
    askCommand: ({required push, required commit, required machine, required command}) =>
        askToTryThePush(context, push: push, commit: commit, machine: machine, command: command),
    terminal:
        ({
          required title,
          required explanation,
          required machine,
          required command,
          required key,
          onExit,
          shown,
          typedIn,
        }) => runInATerminal(
          context,
          title: title,
          explanation: explanation,
          machine: machine,
          command: command,
          open: widget.services.sessions.openTerminal,
          onExit: onExit,
          shown: shown,
          typedIn: typedIn,
          key: Key(key),
        ),
    askToEnd: _askToEndTheTrial,
    notWatchedYet: _notWatchedYet,
    stillShows: _stillShows,
    open: () => mounted,
  );

  /// Starts a trial of the push looked at, on [on], its own machine.
  Future<void> _tryThePush({Machine? on}) => _pushTrials.tryThePush(on ?? widget.services.machines.current);

  /// Opens the shell of the trial standing for the push looked at on [on].
  Future<void> _openTheTrial({Machine? on}) => _pushTrials.openTheTrial(on ?? widget.services.machines.current);

  /// Stops and removes the trial standing for the push looked at on [on].
  Future<void> _endTheTrial({Machine? on}) => _pushTrials.endTheTrial(on ?? widget.services.machines.current);

  /// Says why the trial that stands is not used; answers whether to stop and remove it, offered only where [canEnd].
  Future<bool> _askToEndTheTrial(String words, {required bool canEnd}) =>
      askToEndTheTrial(context, words, canEnd: canEnd);

  /// The host key fingerprints the first forge kept here publishes for itself; none where none
  /// answers.
  Future<List<String>> _publishedHostKeys() => _forges.publishedHostKeys();

  /// Fetches [push] into a clone of this computer the person chooses, in a terminal of the window's own so a host key
  /// or a passphrase can be answered: only once the folder is a clone of the push's repository, and never through a
  /// shell. What came of it, read from the clone; null where nothing was asked.
  Future<String?> _fetchHere(PendingPush push, {required Machine on, String? login}) => _fetchingHere.fetchPush(
    push,
    on: on,
    login: login,
    // Read before the first wait: the gate may be of another project by the time the folder is chosen.
    project: widget.services.gate.project,
    pickAFolder: widget.services.pickAFolder,
    terminal:
        ({
          required title,
          required explanation,
          required machine,
          required command,
          required stillWorking,
          required cancel,
          required lastLine,
          required finish,
        }) => runInATerminal(
          context,
          title: title,
          explanation: explanation,
          machine: machine,
          command: command,
          open: widget.services.sessions.openTerminal,
          stillWorking: stillWorking,
          cancel: cancel,
          lastLine: lastLine,
          finish: finish,
        ),
    open: () => mounted,
  );

  /// Drops the request being judged, with why in the person's words for the task it came from.
  Future<void> _reject({Machine? on}) => _pushApprovalActs.reject(on: on);

  /// The second wizard: another user that runs work on a machine prepared before, watched as a
  /// machine of its own — its own daemon, tasks and vault.
  Future<void> _addAUser() => _addAMachine(only: MachineKind.newUser);

  /// Asks which user a new machine runs work as: the one Porelo's setup script creates there.
  Future<void> _askTheWorkUser() async {
    final name = await showDialog<String>(
      context: context,
      builder: (context) => WorkUserDialog(current: widget.services.settings.workUser),
    );
    if (name != null) await widget.services.settings.setWorkUser(name);
  }

  /// The life of the daemons of the machines watched, asking this window through what it is given.
  DaemonLife get _daemonLife => DaemonLife(machines: widget.services.machines, operations: widget.services.operations);

  /// Asks for another machine to watch, starts watching it, and goes there.
  Future<void> _addAMachine({MachineKind? only}) => _daemonLife.addAMachine(
    ask: (thenConnections) => askForAMachineWatchedBy(
      context,
      widget.services,
      only: only,
      starting: _daemonLife.startAskedInTheDialog,
      thenConnections: thenConnections,
    ),
    stillHere: () => mounted,
    checkWhenShown: _checkWhenShown,
    openMachine: widget.services.shell.openMachine,
    showConnections: _showConnections,
  );

  /// Starts Porelo where it is not answering, then checks the machine once it answers.
  Future<void> _startThenCheck({Machine? on}) async {
    final machine = on ?? widget.services.machines.current;
    if (!await _startTheDaemon(on: machine)) return;
    await _checkOnceItAnswers(machine);
  }

  /// Checks [machine] the first time it is the one shown and answers, once.
  void _checkWhenShown(Machine machine) => _daemonLife.checkWhenShown(
    machine,
    stillHere: () => mounted,
    afterFrame: (callback) => WidgetsBinding.instance.addPostFrameCallback((_) => callback()),
    check: _checkFirstTime,
  );

  Future<void> _checkFirstTime(Machine machine) => _watch.checkFirstTime(machine);

  /// Checks [machine] once it answers, if it is still the one shown. Waits half a minute at most.
  Future<void> _checkOnceItAnswers(Machine machine) => _daemonLife.checkOnceItAnswers(
    machine,
    windowHere: () => mounted,
    check: (each) => _checkTheMachine(on: each),
  );

  /// Offers to start a daemon on a machine that is not answering, and starts it on a yes; answers whether it was asked
  /// to.
  Future<bool> _startTheDaemon({Machine? on}) => _daemonLife.startTheDaemon(
    on ?? widget.services.machines.current,
    windowHere: () => mounted,
    confirm: (machine) => askToStartTheDaemon(context, machine),
  );

  /// Offers to stop the daemon on a machine that answers, says first what that costs, and stops it on a yes.
  Future<void> _stopTheDaemon({Machine? on}) => _daemonLife.stopTheDaemon(
    on ?? widget.services.machines.current,
    windowHere: () => mounted,
    notWatchedYet: _notWatchedYet,
    confirm: (machine, {required running, required waiting}) =>
        askToStopTheDaemon(context, machine, running: running, waiting: waiting),
  );

  /// Shows what a tile's agent writes on the whole right side, following, as its agent formats it.
  /// Closing it makes it small again: it stays on its tile all along.
  void _enlargeConsole(Tile tile) {
    final task = tile.task;
    if (task == null) return;
    _actOn(tile);
    widget.services.logs.open(tile.fleet.backend, task.name, taskLog, formatted: true);
    widget.services.shell.openLog(task.name, taskLog, formatted: true);
  }

  /// Asks which log, then opens it. Reading starts whether or not it stays on screen.
  Future<void> _askWhichLog(Task task) async {
    final fleet = _fleet;
    if (fleet == null) return _notWatchedYet();
    final log = await askWhichLog(context, task: task.name, logs: fleet.backend.logsOf(task.name));
    if (log == null) return;
    widget.services.logs.open(fleet.backend, task.name, log);
    widget.services.shell.openLog(task.name, log);
  }

  /// Asks before removing, then removes. The refusal, if there is one, arrives on its own.
  Future<void> _askToRemove(Task task) async {
    final fleet = _fleet;
    if (fleet == null) return _notWatchedYet();
    final agreed = await confirmRemove(context, task: task.shown, running: task.running);
    if (!agreed) return;
    await fleet.removeEvenIfRunning(task.name);
  }

  /// Takes a piece of work down and starts it again from scratch.
  Future<void> _recreate(Task task) async {
    // The machine the task is on, whichever is chosen while it is confirmed or cleared.
    final machine = widget.services.machines.current;
    final fleet = _fleet;
    if (fleet == null) return _notWatchedYet(machine);
    await _daemonLife.recreate(
      task,
      machine: machine,
      fleet: fleet,
      confirm: () => confirmRecreate(context, task: task.shown, helpers: task.helpers),
      windowHere: () => mounted,
      openOperation: widget.services.shell.openOperation,
    );
  }

  /// Finds a command and opens its home.
  Future<void> _openFinder() => FinderRun(
    machines: widget.services.machines,
    shell: widget.services.shell,
    hostRuns: _hostRuns,
    machinePlaceOwner: () => _machinePlaceOwner,
    organization: () => _organization?.view?.name,
    commands: () => _commands(ofBlocks: true),
    ask: (commands) => showCommandFinder(context, commands),
    beforeNavigation: _beforeNavigation,
    open: () => mounted,
  ).openFinder();

  void _openWork() =>
      _workActions.openWork(held: widget.services.held, handIns: _handIns, notWatchedYet: _notWatchedYet);

  /// Reports what the project file opens, creating nothing.
  void _checkWorkCanStart({String? repository}) => _startForm.checkWorkCanStart(repository: repository);

  @override
  Widget build(BuildContext context) {
    final commands = _commands().where((command) => command.visible).toList();
    final shortcuts = <ShortcutActivator, Intent>{
      for (final command in commands)
        if (command.shortcut != null) command.shortcut!: RunCommand(command.id),
    };
    final size = WindowSize.fromContext(context);

    return Shortcuts(
      shortcuts: shortcuts,
      child: Actions(
        actions: <Type, Action<Intent>>{
          RunCommand: CallbackAction<RunCommand>(
            onInvoke: (intent) {
              if (intent.id == 'detail.close' && (_scaffold.currentState?.isDrawerOpen ?? false)) {
                _leaveDrawer();
                return null;
              }
              for (final command in commands) {
                if (command.id != intent.id) continue;
                if (command.available) command.run();
                return null;
              }
              return null;
            },
          ),
        },
        child: Focus(
          focusNode: _frameFocus,
          autofocus: true,
          child: Scaffold(
            key: _scaffold,
            appBar: _appBar(size, commands),
            onDrawerChanged: (open) {
              if (open) widget.services.shell.revealPlace();
              if (!open) _menuFocus.requestFocus();
            },
            // Behind the menu button when the window is narrow: the work gets the width.
            drawer: size.showsTreeBeside
                ? null
                : Drawer(
                    width: WindowSize.drawerWidth(context),
                    child: SafeArea(child: _rail(WindowSize.drawerWidth(context))),
                  ),
            body: SafeArea(
              child: Column(
                children: <Widget>[
                  if (widget.services.newerVersion.arrived) NewerVersionBanner(onRestart: () => SystemNavigator.pop()),
                  Expanded(
                    // Stretched, so a page shorter than the window starts under the title bar, never centred.
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        if (size.showsTreeBeside) ...<Widget>[
                          _rail(Sizes.tree),
                          const VerticalDivider(width: Sizes.divider),
                        ],
                        Expanded(
                          child: switch (widget.services.shell.section) {
                            Section.work => _workArea(),
                            Section.attention => _needsYou(),
                            Section.block => _beneath(_opened(), _blockPage()),
                            Section.cards => _explained(
                              'cards',
                              Section.cards.label,
                              pageWords['cards']!,
                              _cardsPage(),
                              ownHead: true,
                            ),
                            Section.organizations => _organizationsFacts(),
                            Section.machines =>
                              _organizationHost == null || _organization == null
                                  ? _machinesFacts()
                                  : _machineOnePage(_organizationHost!, explanationId: 'machine'),
                            Section.projects => _projectsPage(),
                            Section.forges => _forgesPage(),
                            Section.organization =>
                              widget.services.shell.place.organizationSection == null
                                  ? _organizationsFacts(one: true)
                                  : _organizationPage(),
                            Section.forge => _forgePage(),
                            Section.machine || Section.project => ListenableBuilder(
                              listenable: _hostRuns,
                              builder: (context, _) => widget.services.shell.section == Section.project
                                  ? _machineArea()
                                  : switch (widget.services.shell.place.machineSection) {
                                      null => _machineFacts(),
                                      final MachineSection section => _machineSection(section),
                                    },
                            ),
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  final _menuFocus = FocusNode(debugLabel: 'Open navigation menu');

  Widget _blockPage() =>
      _blocks?.page(widget.services.shell.place) ?? const Center(child: Text('This window has no such page.'));

  Widget _cardsPage() => switch (widget.services.identity) {
    final identity? => IdentityPage(model: identity),
    // Only a window built without one, as in a test of another page: nothing here can read the key then.
    null => const Center(child: Text('Your key and card cannot be read in this window.')),
  };

  /// What moves the window to a place of the tree or to a section of a machine.
  late final _treePlace = TreePlace(
    machines: widget.services.machines,
    shell: widget.services.shell,
    beforeNavigation: _beforeNavigation,
    isPreparing: (name) => _hostRuns.preparing.any((run) => run.name == name),
    leaveDrawer: _leaveDrawer,
    leaveDetails: () {
      setState(() {
        _organizationProject = null;
        _organizationHost = null;
        _organizationHostFrom = null;
        _organizationProjectFrom = null;
        _pageProject.from = null;
      });
    },
    clearSearch: () => _workView.search.clear(),
    readMachineSection: _readMachineSection,
    open: () => mounted,
  );

  void _chooseTreePlace(ShellPlace place, bool branch, {bool selectMachine = true}) =>
      _treePlace.choose(place, branch, selectMachine: selectMachine);

  void _goToMachineSection(MachineSection section, {Machine? on}) => _treePlace.goToMachineSection(section, on: on);

  /// Whether [machine] is one an organization's card names, so its managing is its Machine Admins' list.
  bool _hasMachineAdmins(Machine machine) =>
      _onTheOrganizationsPage(machine) &&
      (_organization?.view?.hosts.any((host) => host.name == machine.hostCard!.name) ?? false);

  /// Whether [machine]'s page is its organization's page of it, as a machine an organization's card names is.
  bool _onTheOrganizationsPage(Machine machine) => machine.hostCard != null && _organization != null;

  /// The way back from one of [machine]'s sections: its machines, then the machine.
  List<LeafPathStep> _machineSectionPath(Machine machine) => [
    (label: 'My machines', go: () => _chooseTreePlace(const ShellPlace(Section.machines), true)),
    (label: machine.name, go: () => widget.services.shell.openMachine(machine)),
  ];

  Widget _machineSection(MachineSection section) => MachineSectionPage(
    section: section,
    services: widget.services,
    toolsFor: _toolsFor,
    readAt: _sectionReadAt,
    filters: _sectionFilters,
    organizationView: () => _organization?.view,
    pathOf: _machineSectionPath,
    opened: _opened,
    facts: _machineFacts,
    tasks: (machine) => _workArea(onlyMachine: machine),
    explainedLeaf: _explainedLeaf,
    vaultPage: _machineVault,
    toolPage: _machineToolPage,
    projectRows: (machine) => machineProjectRows(
      machine: machine,
      machines: widget.services.machines,
      onProject: (project) => _openPageProject(
        machine,
        project,
        from: ShellPlace(Section.machine, machine: machine, machineSection: MachineSection.projects),
      ),
      projectCommands: (project) => _pageProjectCommands(machine, project),
      waits: (project) => _waitWords(machine, project.name),
    ),
    hasMachineAdmins: _hasMachineAdmins,
    onePage: _machineOnePage,
    consoleLine: _sshConsoleLine,
    onTryAgain: _tryTheSectionAgain,
  );

  /// Asks [fleet] to answer again, then reads [section] of [machine] anew while it is still watched.
  Future<void> _tryTheSectionAgain(Machine machine, MachineSection section, FleetModel fleet) async {
    await fleet.refresh();
    if (mounted && widget.services.machines.all.contains(machine)) {
      setState(() => _sectionRetries[machine] = (_sectionRetries[machine] ?? 0) + 1);
      await _readMachineSection(machine, section);
    }
  }

  /// The SSH Console's line on [machine], as root where [asRoot]: root is asked of the organization again at the press,
  /// so a role taken meanwhile opens nothing.
  List<String> _sshConsoleLine(Machine machine, {required bool asRoot}) {
    if (asRoot && !rootConsoleOffered(machine, _organization?.view)) {
      throw StateError("Only a person listed as ${machine.name}'s admin logs in there as root.");
    }
    return sshConsoleCommand(machine, asRoot: asRoot);
  }

  /// [machine]'s vault, as [fleet], which watches it, reads it.
  Widget _machineVault(Machine machine, FleetModel fleet, MachineTools tools, LeafHead head) => MachineVaultPage(
    machine: machine,
    fleet: fleet,
    tools: tools,
    head: head,
    menu: _machineMenu(on: machine),
    services: widget.services,
    hostRuns: _hostRuns,
    onGiveUp: (host) => unawaited(_giveUpHost(host)),
    onUnlock: () => unawaited(_unlockMachine(machine)),
    onMake: () => unawaited(_makeTheVault(on: machine)),
    onGrant: (credential) => unawaited(_grant(credential, on: machine)),
  );

  final _providerCards = <Machine, GlobalKey>{};
  final _destinationCards = <Machine, GlobalKey>{};
  final _sectionRetries = <Machine, int>{};
  final _sectionReadAt = <String, DateTime>{};
  final _sectionFilters = <String, TextEditingController>{};

  void _revealProviders(Machine machine) {
    final there = _providerCards[machine]?.currentContext;
    if (there != null && there.mounted) unawaited(Scrollable.ensureVisible(there));
  }

  /// Carries one of this computer's credentials for [provider] to [machine]'s vault, porelo to porelo.
  Future<void> _carryCredential(Machine machine, MachineTools tools, Provider provider) => carryCredentialTo(
    context,
    machine: machine,
    tools: tools,
    provider: provider,
    machines: widget.services.machines,
    thisComputer: widget.services.thisComputer,
    stillWatching: () => mounted && _stillWatching(machine, tools),
    notWatchedYet: () => _notWatchedYet(machine),
  );

  late final _providerImport = ProviderImport(
    machines: widget.services.machines,
    shell: widget.services.shell,
    stillWatching: _stillWatching,
    notWatchedYet: _notWatchedYet,
    afterFrame: (callback) => WidgetsBinding.instance.addPostFrameCallback((_) => callback()),
    revealProviders: _revealProviders,
    open: () => mounted,
  );

  /// One of [machine]'s tool pages, as [fleet], which watches it, reads it.
  Widget _machineToolPage(
    Machine machine,
    FleetModel fleet,
    MachineSection section,
    MachineTools tools,
    LeafHead head,
  ) => MachineToolPage(
    machine: machine,
    fleet: fleet,
    section: section,
    tools: tools,
    head: head,
    destinationsKey: () => _destinationCards.putIfAbsent(machine, GlobalKey.new),
    providersKey: () => _providerCards.putIfAbsent(machine, GlobalKey.new),
    readAgain: _sectionRetries[machine] ?? 0,
    keysAt: widget.services.machines.setup.sshDirectory,
    pick: widget.services.pickAFile,
    onAddConnection: () => unawaited(_addAConnection(on: machine)),
    onStoreInATerminal: () => unawaited(_storeInATerminal(on: machine)),
    onSendAKey: ({String? file, String? pasted}) => _sendAKey(file: file, pasted: pasted, on: machine),
    onRevealProviders: () => _revealProviders(machine),
    onImport: (agent) => unawaited(_providerImport.run(machine, tools, agent)),
    onCarry: (provider) => unawaited(_carryCredential(machine, tools, provider)),
    onCheckAgain: () => unawaited(_readMachineSection(machine, MachineSection.health)),
  );

  Widget _machinesFacts() =>
      _opened() ??
      MachinesFacts(
        services: widget.services,
        hostRuns: _hostRuns,
        attention: _attention,
        commands: _commands(),
        inOrganization: _organization != null,
      );

  Widget _machineFacts({bool managing = false, LeafHead? head}) => MachineFacts(
    services: widget.services,
    hostRuns: _hostRuns,
    managing: managing,
    head: head,
    pageMachine: _pageMachine,
    openedOver: _opened,
    preparationCommands: _preparationCommands,
    toolsFor: _toolsFor,
    keepTheVaultButtonTrue: _keepTheVaultButtonTrue,
    managingPage: _managingPage,
    onOrganizationsPage: _onTheOrganizationsPage,
    menuOf: (machine) => _machineMenu(on: machine),
    panicOf: _machinePanic,
    vaultButtons: _vaultButtonsFor,
    onePage: (host, {work, explanationId}) => _machineOnePage(host, work: work, explanationId: explanationId),
    onMyMachines: () => _chooseTreePlace(const ShellPlace(Section.machines), true),
  );

  /// A machine's managing page: its head once, its facts as four tiles, its actions with the
  /// reason a waiting one waits beside it, and what cannot be undone apart.
  Widget _managingPage(Machine machine, FleetModel fleet, MachineTools tools, VaultState? vault, LeafHead head) =>
      MachineManaging(
        machine: machine,
        fleet: fleet,
        tools: tools,
        vault: vault,
        head: head,
        services: widget.services,
        menu: _machineMenu(on: machine),
        panic: _machinePanic(machine),
        sectionReadAt: _sectionReadAt,
      );

  List<Command> _organizationFactsCommands() => [
    ...organizationAddressCommands(context, _organization),
    if (_organization?.view == null) makeMyCardCommand(context, _organization),
    if (_organization case final organization?)
      Command(
        id: 'organization.refresh',
        label: 'Refresh',
        group: 'Organization',
        home: Home.organizationRow,
        run: () => unawaited(organization.refresh()),
      ),
  ];

  Widget _organizationsFacts({bool one = false}) => OrganizationsFacts(
    services: widget.services,
    organization: _organization,
    opened: _opened,
    factsCommands: _organizationFactsCommands,
    onPlace: _chooseTreePlace,
    one: one,
  );

  /// Where you are, and what belongs to no machine: the finder, another machine, options, about.
  PreferredSizeWidget _appBar(WindowSize size, List<Command> commands) => ShellAppBar(
    size: size,
    commands: commands,
    services: widget.services,
    fleet: _fleet,
    organization: _organization,
    blocks: _blocks,
    hasMachineAdmins: _hasMachineAdmins,
    menuFocus: _menuFocus,
    optionsFocus: _optionsFocus,
    firstChoiceFocus: _firstChoiceFocus,
    onOpenMenu: () => _scaffold.currentState?.openDrawer(),
    onOpenFinder: () => unawaited(_openFinder()),
    onAddMachine: () => unawaited(_addAMachine()),
    onShowAbout: _showAbout,
  );

  /// Closes the drawer the tree is in, when it is in one, before going where it was asked.
  void _leaveDrawer() {
    final scaffold = _scaffold.currentState;
    if (scaffold != null && scaffold.isDrawerOpen) scaffold.closeDrawer();
  }

  /// The daily work, what needs a person, and setting up apart under them.
  Widget _rail(double width) => RailPanel(
    width: width,
    services: widget.services,
    attention: _attention,
    forges: _forges,
    forgeRecords: _forgeRecords,
    hostRuns: _hostRuns,
    workView: _workView,
    blocks: _blocks,
    organization: _organization,
    heldConnections: () => _heldConnections,
    watchedNames: () => _watchedNames,
    hasMachineAdmins: _hasMachineAdmins,
    onPlace: _chooseTreePlace,
    onGo: _goToSection,
    onRefresh: () => unawaited(_refreshAll()),
    onStopEverywhere: () => unawaited(_stopEverywhere()),
  );

  void _goToSection(Section section) {
    if (!_beforeNavigation(section, () => _goToSection(section))) return;
    _leaveDrawer();
    setState(() {
      _organizationProject = null;
      _organizationHost = null;
      _organizationHostFrom = null;
      _organizationProjectFrom = null;
    });
    if (section == Section.work) _workView.search.clear();
    widget.services.shell.goTo(section);
  }

  /// What the page [id] is for, in [parts], above [page]. Its `i` stands on the list titled [title]; where
  /// the page has no such list, [ownHead] gives it a head of its own.
  Widget _explained(
    String id,
    String title,
    List<({String title, String words})> parts,
    Widget page, {
    bool ownHead = false,
    bool wordsInPage = false,
  }) => ExplainedPage(
    id: id,
    title: title,
    settings: widget.services.settings,
    parts: parts,
    page: page,
    ownHead: ownHead,
    wordsInPage: wordsInPage,
  );

  /// [page], a single list drawn as a leaf, with the `i` and the words of the page [id] on that list's head.
  Widget _explainedLeaf(String id, Widget page) =>
      PageExplanationScope(title: '', id: id, settings: widget.services.settings, parts: pageWords[id]!, child: page);

  /// [page], opened over the frame, with the `i` and the words of the page [id] on its pane's head.
  Widget _explainedHead(String id, Widget page) => PageExplanationScope(
    title: '',
    id: id,
    settings: widget.services.settings,
    parts: pageWords[id]!,
    onHead: true,
    child: page,
  );

  /// Every project on every machine, and the ways to set one up: setting up, out of the daily way.
  Widget _projectsPage() => MyProjectsPage(
    services: widget.services,
    attention: _attention,
    organization: _organization,
    organizationProjectOpen: _organizationProject != null,
    opened: _opened,
    organizationProjects: _organizationProjects,
    onProject: _openPageProject,
    menuFor: _pageProjectCommands,
    waits: (machine, project) => _waitWords(machine, project.name),
  );

  /// How the work page was left, kept here so it stays while something takes its place.
  final WorkView _workView = WorkView();

  /// Every piece of work on every machine, or what is open over it.
  Widget _workArea({Machine? onlyMachine}) => WorkArea(
    services: widget.services,
    attention: _attention,
    workView: _workView,
    listFocus: _openedFocus,
    blockTasks: _blockTasks,
    opened: (on) => _opened(on: on),
    onLeaveSession: _leaveTheSessionWithItsPage,
    machineSectionPath: _machineSectionPath,
    onNewWork: (on) => unawaited(_newWork(on: on)),
    onAddMachine: () => unawaited(_addAMachine()),
    tileActions: _tileActions,
    onActOn: _actOn,
    onReadLog: _readLogOf,
    onlyMachine: onlyMachine,
  );

  void _readLogOf(Tile tile) => _needsYouActs.readLogOf(tile);

  /// Starts new work: where first, when there is more than one machine that answers.
  Future<void> _newWork({Machine? on, bool askTheProject = false}) => NewWork(widget.services.machines).start(
    on: on,
    askTheProject: askTheProject,
    askWhere: (answering) => askWhereNewWorkRuns(context, answering),
    askWhichProject: (where, projects) => askWhichProjectNewWorkRunsIn(context, where, projects),
    takesNoWork: _takesNoWork,
    notWatchedYet: _notWatchedYet,
    startInDefault: _startInDefault,
    startWork: ({onChangeProject}) => _startWork(onChangeProject: onChangeProject),
    stillThere: () => mounted,
  );

  /// What a person does from the page of what needs them.
  late final _needsYouActs = NeedsYouActs(
    machines: widget.services.machines,
    shell: widget.services.shell,
    attention: _attention,
    actOn: _actOn,
    enlargeConsole: _enlargeConsole,
    askWhichLog: _askWhichLog,
    openTheGate: _openTheGate,
    openHostRun: _openHostRun,
    previewProjectRemoval: _previewProjectRemoval,
    preparingFor: (project) => _hostRuns.of(project),
    showHostToGive: (host) {
      setState(() {
        _organizationHostFrom = const ShellPlace(Section.attention);
        _organizationHost = host;
      });
    },
    notWatchedYet: _notWatchedYet,
  );

  /// What needs a person. A tile leads to where its work lives.
  Widget _needsYou() => NeedsYouPage(
    services: widget.services,
    attention: _attention,
    organization: _organization,
    lead: _needsYouLead,
    listFocus: _openedFocus,
    forgeTokens: _forgeTokens,
    opened: _opened,
    unlockFor: _unlockFor,
    openVaultFor: _openVaultForPullRequests,
    whyNoRemoval: _whyNoRemoval,
    tileActions: _tileActions,
    onGiveToken: _needsYouActs.giveToken,
    onOpenHost: _needsYouActs.openHost,
    onRemoveProject: _needsYouActs.removeProject,
    onGoToWork: _goToWork,
    onReadLog: _needsYouActs.readLogOf,
    onReview: _needsYouActs.review,
  );

  /// Whether *Running* is what is on screen, the one place a terminal is: nothing opened or refused in
  /// its place.
  bool get _runningIsShown => runningIsShown(
    shell: widget.services.shell,
    machines: widget.services.machines,
    running: () => _workView.running,
    fleetRefusal: () => _fleet?.refusal,
  );

  /// Leaving the tab's page leaves its session: the agent runs on, and coming back opens it again.
  void _leaveTheSessionWithItsPage() {
    if (widget.services.sessions.any && !_runningIsShown) unawaited(widget.services.sessions.leave());
  }

  /// Leaves the wait on the sign-in a failed start offered once its view is no longer open.
  void _leaveTheSignInsWithTheirView() => _starts.leaveTheSignInsWithTheirView(_say);

  /// One machine: its title and menu, then its projects and work, then what it ran.
  Widget _machineArea() => MachineArea(
    services: widget.services,
    fleet: _fleet,
    opened: _opened,
    keepTheVaultButtonTrue: _keepTheVaultButtonTrue,
    body: _machineBody,
  );

  /// Running work on every project, or the selected project with its work under its header.
  void _openPageMachine(Machine machine, {ShellPlace? from}) {
    _organizationHostFrom = from;
    machine = _pageMachine(machine);
    if (widget.services.machines.all.contains(machine)) widget.services.machines.select(machine);
    widget.services.shell.openMachine(machine);
  }

  /// The project's page opened from a machine's: where it came from and where it is.
  late final _pageProject = PageProject(
    machines: widget.services.machines,
    shell: widget.services.shell,
    pageMachine: _pageMachine,
    organizationLists: (project) => _organization?.view?.projects.any((each) => each.name == project) ?? false,
    goToProjects: () => _chooseTreePlace(const ShellPlace(Section.projects), false),
    showOrganizationProject: (project) {
      setState(() {
        _organizationProjectFrom = const ShellPlace(Section.projects);
        _organizationProject = project;
      });
    },
    changed: () => setState(() {}),
  );

  /// What `default` holds on each machine, and taking a repository out of it.
  late final _defaultProject = DefaultProject(
    machines: widget.services.machines,
    shell: widget.services.shell,
    takeOut: (backend, machine, repository) async => (await takeOutOfDefault(backend, machine, repository)).words,
    say: _say,
    notWatchedYet: _notWatchedYet,
    changed: () => setState(() {}),
    open: () => mounted,
  );

  void _openPageProject(Machine machine, String project, {ShellPlace? from}) =>
      _pageProject.open(machine, project, from: from);

  Machine _pageMachine(Machine machine) =>
      widget.services.machines.all
          .where((watched) => watched.name == machine.name && watched.socketPath == machine.socketPath)
          .firstOrNull ??
      machine;

  List<Command> _pageProjectCommands(Machine machine, ProjectOnScreen project) =>
      _commandBuilder.pageProjectCommands(machine, project);

  /// *Bring it to central…* for [project] on [machine], and the way to store a central token there.
  List<Command> _centralCommands(
    Machine machine,
    ProjectOnScreen project, {
    required bool answering,
    HostProgress? heard,
  }) => _commandBuilder.centralCommands(machine, project, answering: answering, heard: heard);

  /// Asks the person, naming the commits [ahead] brings, then brings [project]'s finished main on [machine] to
  /// central through its daemon, and reads the machine, and what the host says of it, again once it answered. A second
  /// press while it asks or runs starts nothing.
  Future<void> _bringToCentral(Machine machine, String project, List<AheadOfCentral> ahead) =>
      _hostActions.bringToCentral(
        machine,
        project,
        ahead,
        agree: (host) => confirmBringToCentral(context, project: project, host: host, ahead: ahead),
        notWatchedYet: _notWatchedYet,
        stillThere: () => mounted,
      );

  /// A server just prepared: connects to it from its new card. Its token is a step of its own, on the wizard's last
  /// page or its row, never a dialog that opens by itself.
  Future<void> _hostReady(String host) => _hostActions.hostReady(host, connect: _connectHost, say: _say);

  /// The use cases of an organization's servers, asking this window.
  HostActions get _hostActions => HostActions(
    machines: widget.services.machines,
    releases: _centralReleases,
    connections: _hostConnections,
    organization: _organization,
  );

  Future<void> _connectHost(String host) async {
    await _organization?.refresh();
    final connections = _hostConnections;
    if (connections == null) {
      throw const OrganizationRefused("This window reads no organization, so it reaches none of its machines.");
    }
    await connections.connect(host);
  }

  /// What the window says and does about the forge token of an organization's servers.
  late final HostTokenSteps _hostTokenSteps = HostTokenSteps(
    services: widget.services,
    hostRuns: _hostRuns,
    readsOrganization: () => _organization != null,
    organizationView: () => _organization?.view,
    hostConnections: () => _hostConnections,
    onOrganizationsPage: _onTheOrganizationsPage,
    connect: _connectHost,
    hostTokens: () => _hostTokens,
    declaredRunning: (host) => _declaredHandOn.running(host),
    busy: (host) => _tokens.busy(host),
    give: (host) => _giveHostToken(host),
    showPage: (step, {required host, required forge}) => showHostTokenPage(
      context,
      step,
      host: host,
      forge: forge,
      stillHere: () => mounted,
      onUnlock: () => _unlockMachine(Machine.local()),
    ),
    feedInATerminal: () => feedTokenInATerminal(context, open: widget.services.sessions.openTerminal),
    open: () => mounted,
  );

  /// Gives a machine the token once at a time, wherever asked from; a given token has the machine asked again by the
  /// token's step, which every page showing it hears.
  late final TokenGiving _tokens = TokenGiving(_hostTokenSteps.giveHostTokenNow);

  /// The row's *Give it your token…*, never twice at once to one machine: see [HostTokenSteps.giveHostTokenNow].
  Future<String?> _giveHostToken(String host, {bool atOnce = false}) => _tokens.give(host, atOnce: atOnce);

  /// The token this computer's Porelo-Vault declares, handed on by itself where a host this person administers waits
  /// for it for a project, once per wait.
  late final _declaredHandOn = DeclaredHandOn(_handOnDeclaredNow);

  /// What is handed to the organization's servers as a token, asking this window.
  OrganizationHostTokens get _hostTokens => OrganizationHostTokens(
    machines: widget.services.machines,
    organization: _organization,
    hostConnections: _hostConnections,
    tokens: _tokens,
    declaredHandOn: _declaredHandOn,
    stepFor: _hostTokenSteps.step,
  );

  /// Hands [host] the declared token without the token's page, as one of [_tokens]: where none is declared, nothing
  /// opens and the rows ask as before.
  Future<HandOn> _handOnDeclaredNow(String host) => _hostTokens.handOnDeclaredNow(host);

  /// Hands the declared token on by itself to each host this person administers that is heard waiting for it for a
  /// project, once per wait.
  void _handOnDeclaredTokens() => _hostTokens.handOnDeclaredTokens(stillHere: () => mounted, heardFrom: _heardFrom);

  /// Asks each connected machine its Machine Admin may ask how far it has come, once, and shows what it said.
  void _askHostsOnce() {
    final view = _organization?.view;
    if (view != null) _hostConnections?.askOnce(view);
    if (mounted) setState(() {});
  }

  /// What [machine] said last, where an organization's card names it; null for one no card names.
  HostProgress? _heardFrom(Machine machine) => _hostTokenSteps.heardFrom(machine);

  /// What the Porelo of the machine [host] names lists of its projects and when; null where it is not watched or read.
  ({List<Project> projects, DateTime at})? _listedOn(String host) => _hostTokenSteps.listedOn(host);

  /// What the project waits for on [machine] in words beside it, or null.
  String? _waitWords(Machine machine, String project) => _hostTokenSteps.waitWords(machine, project);

  /// Why work cannot start in [project] on [machine] while it waits, or null: none where the machine has taken some
  /// of it, whose rows each say whether work starts in them.
  String? _waitWhyNot(Machine machine, String project) =>
      _onTheOrganizationsPage(machine) && _takesNoWork(machine, project)
      ? waitsWhyNot(host: machine.hostCard!.name, project: project, waits: _waitWords(machine, project))
      : null;

  /// Whether [project] waits on [machine] with nothing of it taken there, so no work starts in it at all.
  bool _takesNoWork(Machine machine, String project) =>
      _hostTokenSteps.waitOn(machine, project)?.taken.isEmpty ?? false;

  /// *Give it my … token…* for [project] on [machine], where it waits for the token; offered to its Machine Admin.
  Command? _giveTokenFor(Machine machine, String project) => _hostTokenSteps.giveTokenFor(machine, project);

  /// One project's page on [machine]: under My projects, or, opened [from] the machine, what of it is on that machine,
  /// with the host's [progress] where it was read and why not where [notRead] says.
  Widget _projectPage(
    Machine machine,
    ProjectOnScreen project,
    List<Command> commands,
    String? highlight, {
    ShellPlace? from,
    HostProgress? progress,
    String? notRead,
  }) => ProjectPage(
    machine: machine,
    project: project,
    commands: commands,
    highlight: highlight,
    services: widget.services,
    organization: _organization,
    hostConnections: _hostConnections,
    centralReleases: _centralReleases,
    takingOutOfDefault: _defaultProject.taking,
    homeserverWords: _homeserverWords,
    ports: ProjectPagePorts(
      asListedNow: _hostTokenSteps.asListedNow,
      centralCommands: _centralCommands,
      waitOn: _hostTokenSteps.waitOn,
      heardFrom: _heardFrom,
      giveTokenFor: _giveTokenFor,
      inDefaultOn: _defaultProject.on,
      takeOutOfDefault: _defaultProject.takeOutOfDefault,
      machineSectionPath: _machineSectionPath,
      goTo: (place) => _chooseTreePlace(place, false),
      openPageMachine: _openPageMachine,
      openGeneralProject: _pageProject.openGeneral,
      openPageProject: _openPageProject,
      syncTheUpstream: _syncTheUpstream,
      showTheBackups: _showTheBackups,
      checkWorkCanStart: _checkWorkCanStart,
      openEgress: _openEgress,
      startWork: _startWork,
      startFromTemplate: _startFromTemplate,
    ),
    from: from,
    progress: progress,
    notRead: notRead,
  );

  Widget _machineBody(Machine selected, FleetModel? fleet, String? highlight) => MachineBody(
    selected: selected,
    fleet: fleet,
    highlight: highlight,
    services: widget.services,
    organization: _organization,
    hostConnections: _hostConnections,
    projectOpenedAt: _pageProject.openedAt,
    projectFrom: _pageProject.from,
    shellMounted: () => mounted,
    selectedProjectName: () => _fleet?.selectedProject?.name,
    pageProjectCommands: _pageProjectCommands,
    projectPage: _projectPage,
    onOrganizationsPage: _onTheOrganizationsPage,
    keepTheVaultButtonTrue: _keepTheVaultButtonTrue,
    allCommands: _commands,
    menuOf: (machine) => _machineMenu(on: machine),
    scopeProblem: _itemScopeProblem,
    openPageProject: _openPageProject,
    toolsFor: _toolsFor,
    vaultButtons: _vaultButtonsFor,
    onePageOf: (host, {work, machineProjects}) => _machineOnePage(host, work: work, machineProjects: machineProjects),
    waitWords: _waitWords,
  );

  /// One server's one page, reached from either list: where a person stands, what they do there, and its managing.
  /// Opens *Set up a machine* through the one guard every way to it shares, so quick clicks open one wizard.
  Future<void> _prepareOnce({String? machineName, HostPreparation? startingOver}) async {
    final access = _hostRuns.hostAccess;
    Future<void> open() => _openPrepare(machineName: machineName, startingOver: startingOver);
    return access == null ? open() : access.prepare(open);
  }

  /// Opens *Set up a machine*, with the check where the collection carried here holds one; [startingOver] opens it at
  /// the key of that run, which is let go only once a new one starts.
  Future<void> _openPrepare({String? machineName, HostPreparation? startingOver}) => openPrepare(
    context,
    services: widget.services,
    hostRuns: _hostRuns,
    token: _hostTokenSteps.step,
    onUnlock: () => unawaited(_unlockMachine(Machine.local())),
    machineName: machineName,
    startingOver: startingOver,
  );

  /// Prepares the machine named, where this computer offers preparing at all.
  void Function(String)? get _prepareThisMachine =>
      _commands().any((command) => command.id == 'host.prepare' && command.visible)
      ? (host) => unawaited(_prepareOnce(machineName: host))
      : null;

  /// The preparation running on this computer for the organization's machine [host], as *My machines* lists it.
  HostPreparation? _preparingFor(String host) =>
      _hostRuns.preparing.where((run) => run.record.hostName == host).firstOrNull;

  ShellPlace _organizationDetailOrigin(ShellPlace? from, ShellPlace fallback) =>
      organizationDetailOrigin(from, fallback, _organization?.view?.name);

  List<LeafPathStep> _organizationDetailPath(ShellPlace? from, ShellPlace fallback, VoidCallback back) =>
      organizationDetailPath(
        from,
        fallback,
        back,
        organization: _organization?.view?.name,
        choose: (place, branch) => _chooseTreePlace(place, branch),
      );

  void _backFromOrganizationProject() {
    final origin = _organizationDetailOrigin(_organizationProjectFrom, const ShellPlace(Section.projects));
    _chooseTreePlace(origin, false);
  }

  void _backFromOrganizationHost() {
    final origin = _organizationDetailOrigin(_organizationHostFrom, const ShellPlace(Section.machines));
    _chooseTreePlace(origin, false);
  }

  Widget _machineOnePage(
    String host, {
    Widget? work,
    List<({String name, Widget row})>? machineProjects,
    bool onlyAdmins = false,
    List<LeafPathStep>? path,
    String? explanationId,
    List<({String title, String words})>? explanation,
  }) => MachineOnePage(
    host: host,
    services: widget.services,
    hostRuns: _hostRuns,
    organization: _organization!,
    hostConnections: _hostConnections,
    keys: _keys,
    refresh: _organizationPageRefresh,
    defaultPath: () =>
        _organizationDetailPath(_organizationHostFrom, const ShellPlace(Section.machines), _backFromOrganizationHost),
    prepareThisMachine: () => _prepareThisMachine,
    preparing: _preparingFor,
    onProtocol: (run) => unawaited(_openHostRun(run)),
    onGiveToken: _giveHostToken,
    onStartWork: _machinePageStart.start,
    onBack: _backFromOrganizationHost,
    work: work,
    machineProjects: machineProjects,
    onlyAdmins: onlyAdmins,
    path: path,
    explanationId: explanationId,
    explanation: explanation,
  );

  /// Starts work from the page of one machine an organization's card names.
  late final _machinePageStart = MachinePageStart(
    machines: widget.services.machines,
    shell: widget.services.shell,
    fleet: () => _fleet,
    takesNoWork: _takesNoWork,
    newWork: (machine) => _newWork(on: machine),
    startInDefault: _startInDefault,
    startFromTheMachinePage: _startFromTheMachinePage,
    open: () => mounted,
  );

  void _homeserversChanged() {
    if (mounted) setState(() {});
  }

  /// Where a Matrix client here reaches [project]'s homeserver on [machine], or why it cannot; null
  /// where nobody joined its conversation from here.
  String? _homeserverWords(Machine machine, String project) {
    final port = _homeservers.portOf(machine, project);
    if (port != null) return 'A Matrix client here reaches its homeserver at http://127.0.0.1:$port.';
    final problem = _homeservers.problemOf(machine, project);
    return problem == null ? null : 'Its homeserver is not reachable from here: $problem';
  }

  /// What is open over the frame, or null when nothing is.
  ///
  /// Resolved rather than read straight off the model, because what a view points at can go away
  /// underneath it: work that stopped existing, an operation this session never had.
  Widget? _opened({Machine? on}) => switch (_openedView(on: on)) {
    final view? => _explainedHead(openedPageId(widget.services.shell.opened), view),
    null => null,
  };

  /// The page opened over the frame, without its explanation.
  Widget? _openedView({Machine? on}) => openedView(
    widget.services,
    OpenedViewPorts(
      handing: _handing,
      handIns: _handIns,
      blockTasks: _blockTasks,
      focusNode: _openedFocus,
      runs: _runs,
      signInsAfterAFailedStart: _signInsAfterAFailedStart,
      notWatchedYet: _notWatchedYet,
      storeOnTheHost: _storeOnTheHost,
      restoreTheMirror: _restoreTheMirror,
      removeTheBackup: _removeTheBackup,
      look: _look,
      approve: _approve,
      reject: _reject,
      fetchHere: _fetchHere,
      keepKey: _keepKey,
      refusedKeyInATerminal: _refusedKeyInATerminal,
      tryThePush: _tryThePush,
      openTheTrial: _openTheTrial,
      endTheTrial: _endTheTrial,
      restartCommand: _restartCommand,
    ),
    on: on,
  );

  /// Opens a session on [task] in its tab under *Running*, the one place a terminal is, leaving the one
  /// that was open: **one at a time**.
  void _openSession(Task task, {Machine? on}) {
    _workView.showTab(
      WorkView.placeOf((on ?? widget.services.machines.current).name, task.name),
      byHand: task.mode == Mode.unattended,
    );
    widget.services.shell.goTo(Section.work);
    widget.services.shell.close();
  }

  @override
  void dispose() {
    _optionsFocus.dispose();
    _firstChoiceFocus.dispose();
    _watch.dispose();
    _attention
      ..removeListener(_storeMissingForgeTokens)
      ..dispose();
    _stopPanelNotices?.call();
    _blockTasks?.dispose();
    _blockPanels?.dispose();
    _needsYouLead.dispose();
    _signInsNeeded.dispose();
    _forgeTokens.dispose();
    widget.services.machines.pauseAutomaticRetries();
    widget.services.shell.removeListener(_followTreeTool);
    widget.services.shell.beforeNavigation = null;
    _blockRowsChanged?.removeListener(_openBlockRows);
    _blocks?.aboutChanges.removeListener(_blocksSaid);
    widget.services.shell.removeListener(_revealTheBlocksRow);
    widget.services.blocks?.frame = null;
    widget.services.shell.blockAbove = null;
    widget.services.shell.removeListener(_checkOrganizationPlace);
    _organization?.removeListener(_checkOrganizationPlace);
    widget.services.machines.removeListener(_machineChanged);
    widget.services.machines.removeListener(_forgeRecords.look);
    _forges.removeListener(_forgeRecords.look);
    _forgeRecords.dispose();
    for (final tools in _machineTools.values) {
      _releaseTools(tools);
    }
    _machineTools.clear();
    _providerCards.clear();
    _destinationCards.clear();
    _sectionRetries.clear();
    for (final filter in _sectionFilters.values) {
      filter.dispose();
    }
    _sectionFilters.clear();
    _sectionReadAt.clear();
    _vaultAskedFor.clear();
    _menuFocus.dispose();
    final source = widget.services.organizationSource;
    if (source is PoreloOrganizationSource) {
      source.prepareForgeWrite = null;
      source.confirmForgeHost = null;
    }
    _organization?.removeListener(_askHostsOnce);
    _hostConnections?.removeListener(_askHostsOnce);
    _organization?.removeListener(_handOnDeclaredTokens);
    _hostConnections?.removeListener(_handOnDeclaredTokens);
    if (_hostConnections?.handOnDeclared == _declaredHandOn.forWaits) {
      _hostConnections
        ?..handOnDeclared = null
        ..handOnStage = null
        ..handOnChanges = null;
    }
    _declaredHandOn.removeListener(_homeserversChanged);
    _declaredHandOn.dispose();
    _tokens.dispose();
    if (widget.services.hostConnections == null) _hostConnections?.dispose();
    _organization?.dispose();
    _centralReleases.removeListener(_homeserversChanged);
    _centralReleases.dispose();
    _starts.dispose();
    widget.services.shell.removeListener(_leaveTheSignInsWithTheirView);
    widget.services.shell.removeListener(_moveKeyboard);
    widget.services.sessions.removeListener(_moveKeyboard);
    widget.services.shell.removeListener(_leaveTheSessionWithItsPage);
    _workView.removeListener(_leaveTheSessionWithItsPage);
    _workView.removeListener(_moveKeyboard);
    widget.services.settings.removeListener(_keepRefreshing);
    _refresh.dispose();
    _leaving.dispose();
    _homeservers.removeListener(_homeserversChanged);
    widget.services.hostAccess?.removeListener(_homeserversChanged);
    _workView.dispose();
    _hostRuns.dispose();
    _homeservers.dispose();
    _openedFocus.dispose();
    _frameFocus.dispose();
    _handing.dispose();
    _handIns.dispose();
    _startingAgents.dispose();
    // Only the one made here: a connection the app handed in is the app's.
    if (widget.services.forges == null) _forges.dispose();
    super.dispose();
  }
}
