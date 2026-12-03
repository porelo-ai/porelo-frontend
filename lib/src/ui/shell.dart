import 'dart:async';
import 'dart:io';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:guided_walk/guided_walk.dart';

import '../app/central_release.dart';
import '../app/desk.dart';
import '../app/log_files.dart';
import '../app/identity.dart';
import '../app/environment_tokens.dart';
import '../app/homeserver_forwards.dart';
import '../app/host_check_run.dart';
import '../app/host_access.dart';
import '../app/host_progress.dart' show HostProgress, HostProjectProgress, HostRepositoryProgress;
import '../app/host_forge_token.dart';
import '../app/host_pull_requests.dart' show PullRequestsRefusedRow;
import '../app/host_runs.dart';
import '../app/host_actions.dart';
import '../app/product.dart';
import '../app/forge.dart';
import '../app/forge_connection.dart';
import '../app/forge_records.dart';
import '../app/forge_key_check.dart';
import '../app/machine_binding.dart';
import '../app/machine_actions.dart';
import '../app/new_work.dart';
import '../app/project_forge.dart';
import '../app/window_leaving.dart';
import '../app/window_read_all.dart';
import '../app/push_approval.dart';
import '../app/push_trial.dart';
import '../app/tell_words.dart';
import '../app/machine_tools.dart';
import '../app/machine_clearing.dart';
import '../app/login_forward.dart';
import '../app/granting.dart';
import '../app/attention.dart';
import '../app/commands.dart';
import '../app/credential_carry.dart';
import '../app/fleet_backend.dart';
import '../app/room_setup.dart';
import '../app/fleet_model.dart';
import '../app/declared_hand_on.dart';
import '../app/host_token.dart';
import '../app/run_here.dart';
import '../app/organization_source.dart';
import '../app/token_giving.dart';
import '../app/token_hand_on.dart';
import '../app/porelo_organization_source.dart';
import '../app/egress.dart';
import '../app/agent_inventory.dart';
import '../app/authentication.dart';
import '../app/backups.dart';
import '../app/emergency_stop.dart';
import '../app/missing_credentials.dart';
import '../app/start_refusals.dart' show SignInsNeeded;
import '../app/start_agents.dart';
import '../app/start_work.dart';
import '../app/templates.dart';
import '../app/tunnel.dart';
import '../app/vault.dart';
import '../app/vault_devices.dart' show sitsAtTheMachine;
import '../app/widening.dart';
import '../app/window_log.dart' show LogLevel, windowLog, windowLogFile;
import '../app/work_held.dart';
import '../app/gate.dart';
import '../app/host_readiness.dart';
import '../app/logs.dart';
import '../app/notifications.dart';
import '../app/machines.dart';
import '../app/narrowing.dart';
import '../app/newer_version.dart';
import '../app/operations.dart';
import '../app/connections.dart';
import '../app/conversation.dart';
import '../app/vault_unlock.dart';
import '../app/project_deletion.dart';
import '../app/hand_in.dart';
import '../app/session.dart';
import '../app/ssh_console.dart';
import '../app/unattended_run.dart';
import '../app/work_actions.dart';
import '../app/key_recovery.dart';
import 'key_recovery_dialog.dart';
import 'organization_token_words.dart';
import 'organization_access_dialogs.dart';
import 'central_release_view.dart';
import 'clearing_view.dart';
import '../app/settings.dart';
import '../app/shell_model.dart';
import '../app/planner.dart'
    show
        ForgetsProjects,
        NamesItsLog,
        OffersThePlannerService,
        PlanningReach,
        StartedItsPlanner,
        StartsWhenAsked,
        TakesTheLogLevel,
        plannedProjects,
        plannerServiceStartWords;
import '../app/planner_service.dart';
import '../app/planner_build.dart';
import 'discussion_start_dialog.dart';

import 'package:porelo_block/porelo_block.dart' show BlockAgents, BlockRefusal, BlockTask, BlockWizardStep;

import '../app/links.dart' as links;
import '../app/block_host.dart' show BlockFrame, WindowBlockHost;
import '../app/block_panels.dart';
import '../app/block_tasks.dart';
import '../app/block_window.dart';
import 'block_shell.dart';
import 'planning_embedding.dart';
import 'planning_wizards.dart';

import 'package:porelo_frontend/client.dart';
import 'package:porelo_planning/porelo_planning.dart'
    show
        PlanningBoard,
        PlanningFilter,
        PlanningView,
        PlanningBoards,
        PlanningScreen,
        PlanningSource,
        PlanningTaskOrder,
        PlanningTaskStarted,
        confirmPlanningLeave,
        planningFailureWords,
        planningStoryReviewState;
import 'package:porelo_host/porelo_host.dart'
    show
        CentralToken,
        HostCardSsh,
        HostFilesRefused,
        OpenSsh,
        organizationRefreshArguments,
        organizationRefreshFeedCommand,
        SecretsFile;

import '../app/host_keys.dart' show SshHostKeys;
import '../app/host_token_sources.dart';
import '../app/server_first_login.dart' show tryRootLogin;
import '../app/server_setup.dart';
import 'server_setup_wizard.dart';

import 'attention_view.dart';
import 'command_finder.dart';
import 'command_menu.dart';
import 'clearance_mode_view.dart';
import 'egress_view.dart';
import 'agents_view.dart';
import 'carry_credential_dialog.dart';
import 'authentication_view.dart';
import 'backups_view.dart';
import 'emergency_stop_view.dart';
import 'connection_wizard.dart';
import 'connections_view.dart';
import 'pick_a_file.dart';
import '../app/fetch_here.dart';
import 'unlock_terminal.dart';
import 'project_deletion_view.dart';
import 'projects_page.dart';
import 'machine_details_page.dart';
import 'project_details_page.dart';
import 'shell_rail.dart';
import 'ssh_console_view.dart';
import 'facts_page.dart';
import 'filtered_list_section.dart';
import 'vault_actions.dart';
import 'vault_view.dart';
import 'start_agents_view.dart';
import 'start_work_view.dart';
import 'sign_in_panel.dart';
import '../app/agent_sign_in.dart';
import 'widening_view.dart';
import 'gate_view.dart';
import 'push_trial_dialog.dart';
import 'words_dialog.dart';
import 'host_readiness_view.dart';
import 'how_long.dart';
import 'leaving.dart';
import 'log_view.dart';
import 'machine_switcher.dart';
import 'machine_tree.dart';
import 'machine_view.dart';
import 'managing_page.dart';
import 'expandable_list_row.dart' show StateChip;
import 'machines_page.dart';
import 'narrowing_view.dart';
import 'operations.dart';
import 'panes.dart';
import 'destinations_view.dart';
import 'identity_view.dart';
import 'grant_view.dart';
import 'messages_view.dart';
import 'repositories_view.dart';
import 'project_forge_view.dart';
import 'organization_host_pages.dart';
import 'organization_page.dart';
import 'page_explanation.dart';
import 'page_words.dart';
import 'organization_dialogs.dart';
import 'organization_project_pages.dart';
import 'default_view.dart';
import 'forges_page.dart';
import 'peers_view.dart';
import 'prepare_view.dart';
import 'refusal.dart';
import 'status_line.dart';
import 'running_view.dart';
import 'tokens.dart';
import 'window_size.dart';
import 'work_page.dart';
import 'wsl_machine.dart';
import 'dialog_scroll.dart';
import 'host_dialog.dart';
import 'host_give_up_view.dart';
import 'image_settings_view.dart';
import '../wire/limit_factors.dart';

/// What a local project's planning directory is chosen with: the desktop's folder dialog, stood in for in tests.
PickAFolder pickAPlanningDirectory = pickFolderWithTheDesktop;

/// The one window: a rail saying where you are, and that place beside it.
///
/// The rail is what needs a person and then every machine. A machine's place holds everything
/// about it: its title and menu, its projects, its work, and a status line of what it ran. The menu
/// bar keeps only what belongs to no machine. Everything else opens over the frame rather than
/// navigating away from it.
class Shell extends StatefulWidget {
  /// Constructor taking everything the frame renders and acts on.
  const Shell({
    required this.machines,
    required this.shell,
    required this.settings,
    required this.operations,
    required this.logs,
    required this.gate,
    required this.notifications,
    required this.egress,
    required this.widening,
    required this.starting,
    required this.inventory,
    required this.templates,
    required this.stopping,
    required this.vault,
    required this.newerVersion,
    required this.sessions,
    required this.deleting,
    required this.readiness,
    required this.authentication,
    required this.connections,
    this.forges,
    this.settingsDropped = false,
    this.organizationSource,
    this.hostConnections,
    this.connectionsFor,
    this.forgeKeyCheck,
    this.hostAccess,
    this.identity,
    this.pickAFile = pickWithTheDesktop,
    this.pickAFolder = pickFolderWithTheDesktop,
    this.runGitHere = runHere,
    this.thisComputer = thisComputersPorelo,
    required this.backups,
    required this.narrowing,
    required this.held,
    this.planning,
    this.blocks,
    this.walk,
    super.key,
  });

  /// The guided walk, in a development build started with one: shown again from the top bar once
  /// it was put away.
  final WalkSession? walk;

  /// Whether this start dropped settings from before the organization model, which the person is told once.
  final bool settingsDropped;

  /// Optional rehearsal feedback; production starts provide their own flow.

  /// Where the organization is read and changed, absent while this computer reads none.
  final OrganizationSource? organizationSource;

  /// This person's connection to each host of the organization, absent while this computer reads none.
  final HostConnections? hostConnections;

  /// Makes the connections from the organization read here, where [hostConnections] gives none.
  final HostConnections Function(Organization organization)? connectionsFor;

  /// Whether the person's key is listed on their central forge account, absent until supplied.
  final ForgeKeyCheck? forgeKeyCheck;

  /// Who may prepare a host and what goes to the organization, given to host setup and its dialogs.
  final HostAccess? hostAccess;

  /// The local card, absent where nothing reads it.
  final IdentityModel? identity;

  /// The project-scoped Core and host adapters, supplied once their contracts are served.

  /// Every machine being watched, and which one is being acted on.
  final Machines machines;

  /// Where you are, what is open and what the finder is showing.
  final ShellModel shell;

  /// How the interface looks.
  final Settings settings;

  /// What this session has run.
  final Operations operations;

  /// What this session is reading.
  final Logs logs;

  /// What is waiting at the gate of the project being looked at.
  final Gate gate;

  /// What gets told to somebody who is not looking at the window.
  final Notifications notifications;

  /// What the project being looked at may reach.
  final Egress egress;

  /// Letting work that is already running reach something new.
  final Widening widening;

  /// Starting work, and continuing a finished run.
  final StartWork starting;

  /// What agents are installed on the machine being watched.
  final AgentInventory inventory;

  /// The recurring jobs somebody named.
  final Templates templates;

  /// Cutting every form of access at once.
  final EmergencyStop stopping;

  /// What the vault holds.
  final Vault vault;

  /// Whether a newer build has been installed underneath this one.
  final NewerVersion newerVersion;

  /// The shells somebody has open inside running work.
  final Sessions sessions;

  /// Removing what Porelo built for a project.
  final ProjectDeletion deleting;

  /// Whether the machine being acted on can run anything.
  final HostReadiness readiness;

  /// What the machine being acted on can authenticate against.
  final Authentication authentication;

  /// How a machine connects out.
  final Connections connections;

  /// A person's forge login and what it reaches, or null for the platform's own, made when first used.
  final ForgeConnection? forges;

  /// Asks the desktop for a file of this computer. Replaced in tests, which have no desktop.
  final PickAFile pickAFile;

  /// Asks the desktop for a folder of this computer, the clone a waiting push is fetched into. Replaced in tests.
  final PickAFolder pickAFolder;

  /// Runs git on this computer, to check a clone a waiting push is fetched into. Replaced in tests.
  final RunHere runGitHere;

  /// This computer's own Porelo, not yet opened, for a carry to a host. Replaced in tests, which have no socket.
  final CarryingBackend Function() thisComputer;

  /// What has been backed up of the project being looked at.
  final Backups backups;

  /// Taking a name back from work that is already running.
  final Narrowing narrowing;

  /// What the work being looked at holds that never reached the gate.
  final WorkHeld held;

  /// Where the planning place reads its boards and starts story work, absent where nothing serves planning.
  final EmbeddedPlanning? planning;

  /// The building blocks compiled in, absent in a window built without any.
  final BlockWindow? blocks;

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  /// Fetches a waiting push into a clone of this computer, and keeps the folder per repository.
  late final FetchHere _fetchingHere = FetchHere(run: widget.runGitHere);

  final _planningWordsKey = GlobalKey(debugLabel: 'explanation planning');

  /// The settings menu's button, which the menu leads the arrow keys from, and gives the keyboard back to once closed.
  final _optionsFocus = FocusNode(debugLabel: 'options-menu');

  /// The menu's first entry, the zoom in force, which takes the keyboard when the keyboard opens the menu, as a popup's
  /// first entry did; it is never disabled, and a submenu given the keyboard would open at once.
  final _firstChoiceFocus = FocusNode(debugLabel: 'options-menu first choice');

  /// Whether a pointer pressed the settings menu's button since the menu last opened.
  var _optionsByPointer = false;

  /// What is on the machine being acted on while it is watched; null while it is listed and not watched yet, as while
  /// it reconnects, which every reader draws or answers as not answering. Switching machine changes everything drawn
  /// from it.
  FleetModel? get _fleet => widget.machines.watching(widget.machines.current);

  /// Says, where every page shows it, that nothing was done on [machine] (the selected one where none is named), as it is
  /// listed and not watched yet: what the person asked for is never lost without a word.
  void _notWatchedYet([Machine? machine]) {
    if (!mounted) return;
    final name = (machine ?? widget.machines.current).name;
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
    if (widget.machines.watching(on ?? widget.machines.current) case final fleet?) return fleet.say(words);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(key: const Key('said-while-not-watched'), content: Text(words), showCloseIcon: true));
  }

  final _machineTools = <Machine, MachineTools>{};

  MachineTools _toolsFor(Machine machine) => _machineTools.putIfAbsent(machine, () {
    final tools = MachineTools(widget.vault.devices.store);
    if (machine.isThisComputer) tools.vault.addListener(() => _thisVaultChanged(tools));
    for (final model in [
      tools.vault,
      tools.vault.devices,
      tools.connections,
      tools.inventory,
      tools.authentication,
      tools.readiness,
    ]) {
      model.addListener(_homeserversChanged);
    }
    return tools;
  });
  bool _stillWatching(Machine machine, MachineTools tools) =>
      mounted && widget.machines.all.contains(machine) && identical(_machineTools[machine], tools);

  /// The use cases run on one machine, asking this window through what it is given.
  MachineActions get _machineActions =>
      MachineActions(machines: widget.machines, operations: widget.operations, window: _ShellWindow(this));

  void _releaseTools(MachineTools tools) {
    for (final model in [
      tools.vault,
      tools.vault.devices,
      tools.connections,
      tools.inventory,
      tools.authentication,
      tools.readiness,
    ]) {
      model.removeListener(_homeserversChanged);
    }
    tools.dispose();
  }

  void _dropForgottenTools() {
    final watched = widget.machines.all.toSet();
    for (final machine in _machineTools.keys.toList()) {
      if (watched.contains(machine)) continue;
      _releaseTools(_machineTools.remove(machine)!);
      _providerCards.remove(machine);
      _destinationCards.remove(machine);
      _sectionRetries.remove(machine);
      _vaultAskedFor.remove(machine);
      for (final section in MachineSection.values) {
        final key = ShellPlace(Section.machine, machine: machine, machineSection: section).key;
        _sectionReadAt.remove(key);
        if (_treeTool == key) _treeTool = null;
      }
    }
  }

  Machine get _toolMachine {
    final place = widget.shell.place;
    return place.section == Section.machine && place.machine != null && widget.machines.all.contains(place.machine)
        ? place.machine!
        : widget.machines.current;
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
    widget.machines.setup.runOnTheMachine,
    onStored: (machine) => widget.machines.watching(machine)?.pullRequests.askAgain(),
  );

  /// Opens the vault [machine]'s read of its pull requests found shut, then asks for them again: a host's vault by
  /// Core's unlock over its connection, raised again where it is down, any other machine's in its terminal.
  VoidCallback? _openVaultForPullRequests(Machine machine) {
    if (machine.hostCard == null && unlockCommandFor(machine) == null) return null;
    return () => unawaited(() async {
      if (machine.hostCard != null) {
        await widget.machines.tunnels.raiseFor(machine);
      } else {
        await _unlockMachine(machine);
      }
      if (mounted) widget.machines.watching(machine)?.pullRequests.askAgain();
    }());
  }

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
  final _runs = <String, UnattendedRun>{};

  /// The sign-in offered on a start that failed while its agent read not signed in, by operation: **never a second
  /// start**, only the sign-in.
  final _signInsAfterAFailedStart = <String, SigningIn>{};

  /// The sign-ins a planned start was refused for, offered under *Needs you* until the machine says signed in.
  final _signInsNeeded = SignInsNeeded();

  /// What waits on the end of a start to offer its sign-in, by operation: taken off when the window goes.
  final _waitsForAFailedStart = <String, VoidCallback>{};

  /// This build's version, stamped by the package build; a build from source says so.
  static const _version = windowVersion;

  @override
  void initState() {
    super.initState();
    final initialTools = MachineTools.existing(
      vault: widget.vault,
      connections: widget.connections,
      inventory: widget.inventory,
      authentication: widget.authentication,
      readiness: widget.readiness,
    );
    // A recreated frame can receive observations already owned by a different machine.
    final vaultOwner = widget.vault.about;
    final connectionOwner = widget.connections.machine;
    final suppliedOwner = vaultOwner.isNotEmpty ? vaultOwner : connectionOwner;
    final unread =
        widget.vault.state == null &&
        !widget.vault.busy &&
        widget.vault.problem == null &&
        widget.connections.all.isEmpty &&
        !widget.connections.busy &&
        widget.connections.problem == null &&
        !widget.inventory.asked &&
        !widget.inventory.busy &&
        widget.inventory.problem == null &&
        widget.authentication.answer == null &&
        !widget.authentication.busy &&
        widget.authentication.problem == null &&
        widget.readiness.health == null &&
        !widget.readiness.busy &&
        widget.readiness.problem == null;
    final owner = suppliedOwner.isEmpty
        ? (unread ? widget.machines.current : null)
        : widget.machines.all.where((machine) => machine.name == suppliedOwner).firstOrNull;
    if (owner != null && (vaultOwner.isEmpty || connectionOwner.isEmpty || vaultOwner == connectionOwner)) {
      _machineTools[owner] = initialTools;
    }
    widget.machines.resumeAutomaticRetries();
    widget.shell.initializeNavigation(widget.machines.current);
    widget.shell.addListener(_followTreeTool);
    widget.shell.beforeNavigation = _beforeNavigation;
    widget.blocks?.frame = _ShellBlockFrame(this);
    _blockRowsChanged = _blocks?.railChanges?..addListener(_openBlockRows);
    // Not while this frame is built: whoever follows the model may stand above it.
    WidgetsBinding.instance.addPostFrameCallback((_) => _openBlockRows());
    widget.shell.blockAbove = (place) => _blocks?.above(place);
    widget.shell.addListener(_checkOrganizationPlace);
    _organization?.addListener(_checkOrganizationPlace);
    _observedMachine = widget.machines.current;
    widget.machines.addListener(_machineChanged);
    widget.machines.addListener(_forgeRecords.look);
    _forges.addListener(_forgeRecords.look);
    _plannersLog = _plannersLogNow;
    _plannersLevel = _plannersLevelNow;
    if (widget.planning?.client case final Listenable planner) {
      planner.addListener(_plannersLogChanged);
      planner.addListener(_plannerStartChanged);
    }
    // A planner the window started before this frame drew is a start too; said once it has drawn.
    WidgetsBinding.instance.addPostFrameCallback((_) => _plannerStartChanged());
    final source = widget.organizationSource;
    if (source is PoreloOrganizationSource) {
      source.prepareForgeWrite = (repository) =>
          prepareOrganizationForge(context, repository, _forges, open: widget.sessions.openTerminal);
      source.confirmForgeHost = _forgeTrust.ask;
    }
    if (widget.settingsDropped) {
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
      widget.machines,
      hostAccess: widget.hostAccess,
      onReady: _hostReady,
      say: _say,
      // This computer's own daemon, asked afresh over its own socket for each run: its vault keeps hosts' identities.
      identities: () async {
        final here = widget.thisComputer();
        await here.open();
        return here;
      },
    );
    // What the finder offers to give up is known from the start, not only once the Vault page was shown.
    unawaited(_hostRuns.readIdentitiesHere());
    // A read of the organization or the proven identity changes what a host admin is offered at once.
    widget.hostAccess?.addListener(_homeserversChanged);
    // Made before the boards, which leave out what it marks seen.
    _attention = Attention(widget.machines, widget.settings, widget.operations);
    final blocks = widget.blocks?.blocks;
    final panels = _blockPanels = blocks == null ? null : BlockPanels(blocks);
    _blockTasks = blocks == null || panels == null ? null : BlockTasks(blocks, panels);
    if (panels != null) _stopPanelNotices = widget.notifications.watchBlockPanels(panels, open: _openNeedsYou);
    _attention
      ..blockPanels = _blockPanels
      ..blockTasks = _blockTasks
      ..hostRuns = _hostRuns
      ..planning = _planning
      ..signInsNeeded = _signInsNeeded
      ..addListener(_storeMissingForgeTokens);
    if (widget.planning?.reports case final reports?) {
      reports.onProblem = _planningReportProblem;
      reports.onFollowUps = _storyWorkStarted;
    }
    widget.planning?.starts
      ?..chooseDiscussion = _chooseDiscussion
      ..onDiscussionStarted = _discussionStarted
      ..onSignInNeeded = _offerTheSignInAStartNeeded
      ..operations = widget.operations
      ..openOperation = _openAPlannedStart;
    _homeservers = HomeserverForwards(widget.settings);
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
      // A project the organization no longer has is planned nowhere.
      if (change == OrganizationChange.removeProject && input['project'] != null) {
        unawaited(_plannerForgets(input['project']!));
        for (final machine in widget.machines.all) {
          unawaited(_blocksForget(machine, input['project']!));
        }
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
    unawaited(_homeservers.restore(widget.machines));
    // Which forges are set up is read now, asking none of them anything, so a project's menu can say
    // whether its repository's forge is one of them.
    unawaited(_forges.readList());
    // Closing the window is how the interface ends, so the forwards it raised end with it.
    _leaving = AppLifecycleListener(onExitRequested: _letGo);
    widget.shell.addListener(_moveKeyboard);
    widget.sessions.addListener(_moveKeyboard);
    widget.shell.addListener(_leaveTheSessionWithItsPage);
    widget.shell.addListener(_leaveTheSignInsWithTheirView);
    _workView.addListener(_leaveTheSessionWithItsPage);
    _workView.addListener(_moveKeyboard);
    widget.settings.addListener(_keepRefreshing);
    _keepRefreshing();
    _followTreeTool();
  }

  /// How this person stands in each project, which decides whether they may move its work.
  String? _treeTool;
  Machine? _observedMachine;

  /// The boards of the planning the window was given, absent where nothing serves planning: then the planning place
  /// says so, and nothing else in the window asks after planning.
  ///
  /// Each board holds how a start and a stop reach the window, so a row in Needs you can start its work again or stop
  /// it before the planning screen was ever shown, and leaves out of its cards and its Needs you what was marked seen
  /// there.
  late final _planning = switch (widget.planning) {
    final planning? => PlanningBoards(
      planning.client,
      startTask: planning.startTask,
      startOffered: planning.startOffered,
      agents: _planningAgents!,
      wizards: const WindowPlanningWizards(),
      seen: _attention.seen,
      taskChanges: _planningTaskChanges,
    ),
    null => null,
  };

  /// How the planning's tasks are opened, shown as started and stopped through the window, the same for the boards and
  /// the planning screen.
  late final _planningTaskChanges = WindowTaskChanges(
    whyNot: _planningTaskUnavailable,
    opening: _openPlanningTask,
    onStarted: _storyWorkStarted,
    onStop: _storyWorkStopped,
  );

  /// The agents a start of planning work may choose, the same for the boards and the planning screen.
  late final _planningAgents = switch (widget.planning) {
    final planning? => MachinePlanningAgents(
      widget.machines,
      planning.client,
      project: () => widget.shell.place.project,
    ),
    null => null,
  };
  late final _planningHost = ShellPlanningHost(
    widget.shell,
    needsYou: () => widget.shell.goTo(Section.attention),
    handOn: (origin) async {
      if (!mounted) throw const OrganizationRefused('The window was closed before the token was handed on.');
      await prepareForgeForPlanning(context, origin, _forges, open: widget.sessions.openTerminal);
    },
    unlock: () async {
      if (!mounted) throw StateError('The window was closed before the vault was opened.');
      await _unlockMachine(Machine.local());
    },
  );

  /// Start's form for a discussion the planner ordered, on [machine]: the person's agent and model, or null.
  Future<DiscussionChoice?> _chooseDiscussion(Machine machine, String project, PlanningTaskOrder task) async {
    if (!mounted) return null;
    final fleet = widget.machines.watching(machine);
    if (fleet == null) {
      _notWatchedYet(machine);
      return null;
    }
    return showDialog<DiscussionChoice>(
      context: context,
      builder: (_) => DiscussionStartDialog(
        machine: machine.name,
        project: project,
        task: task,
        agents: fleet.backend.agentsOn,
        whyNot: fleet.backend.whyNoDiscussion,
      ),
    );
  }

  /// Opens the operation of a start pressed on the planning screen, as a start from the start form opens its own.
  void _openAPlannedStart(String id) {
    if (!mounted) return;
    _plannedStarts.add(id);
    widget.shell.openOperation(id);
  }

  /// The operations of starts pressed on the planning screen, which *Planning* shows over its page.
  final _plannedStarts = <String>{};

  /// The planning screen, with the operation of a start pressed there over it while that is open. The screen stays
  /// built beneath, so a dialog it opened, such as *Start work*, goes on waiting on its start.
  Widget _planningWithItsStart() {
    final page = _planningPage();
    final start = switch (widget.shell.opened) {
      OperationOpened(:final id) when _plannedStarts.contains(id) => _opened(),
      _ => null,
    };
    return _beneath(start, page);
  }

  /// [page] staying built beneath [start], where one is open.
  Widget _beneath(Widget? start, Widget page) {
    // One shape whether or not it is open, so the screen is never built anew beneath it.
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        // Beneath the operation the board takes no keys and runs no animation, though it stays built.
        Offstage(
          offstage: start != null,
          child: ExcludeFocus(
            excluding: start != null,
            child: TickerMode(enabled: start == null, child: page),
          ),
        ),
        ?start,
      ],
    );
  }

  /// A planned start on [machine] refused because [agent] is not signed in there: its sign-in is offered under
  /// *Needs you*, asked of the machine as after a failed start, until the machine says it is signed in.
  bool _offerTheSignInAStartNeeded(Machine machine, FleetBackend on, String agent, String label) {
    if (!mounted || !widget.machines.all.contains(machine)) return false;
    return _signInsNeeded.need(machine.name, agent, () {
      final signIn = _signInOn(SigningIn(), machine);
      unawaited(signIn.ask(on, agent: agent, label: label));
      return signIn;
    });
  }

  /// A discussion the person started is shown at once: its session open under *Running*, as a task started by hand.
  void _discussionStarted(Machine machine, Task task) {
    if (!mounted || !widget.machines.all.contains(machine)) return;
    _workView.rememberStarted(machine.name, [task], observed: widget.machines.watching(machine)?.tasks ?? const []);
    _workView.showNewTerminal(machine.name, task);
    _openSession(task, on: machine);
  }

  /// The watched machine that provides [source], if one still is.
  Machine? _planningMachine(PlanningSource source, {String? project}) => switch (widget.planning) {
    final planning? => planningMachineOf(widget.machines, planning.client, source, project: project),
    null => null,
  };

  void _machineChanged() {
    _dropForgottenTools();
    _tellListsReadAnew();
    // A push of a machine no longer watched has nobody to say its answer to.
    _centralReleases.forget(keep: {for (final each in widget.machines.all) each.name});
    _leaveTheSignInsOfForgottenMachines();
    final machine = widget.machines.current;
    if (_observedMachine == machine) return;
    _observedMachine = machine;
    _toolsFor(machine).connections.prepareFor(machine.name);
  }

  /// When each card's machine last read its list of projects, as last told to the organization's pages.
  Map<String, DateTime?> _listsRead = const {};

  /// Tells the organization's pages, which follow the connections, that a card's machine read its projects anew: what
  /// they show of the token reads that list too.
  void _tellListsReadAnew() {
    final connections = _hostConnections;
    if (connections == null) return;
    final now = {
      for (final each in widget.machines.all)
        if (each.hostCard != null) each.name: widget.machines.watching(each)?.projectsReadAt,
    };
    if (mapEquals(now, _listsRead)) return;
    _listsRead = now;
    connections.listedAnew();
  }

  void _checkOrganizationPlace() {
    final organization = _organization;
    if (organization == null || organization.view != null || organization.noOrganization) {
      final name = organization?.view?.name;
      if (_organizationProjectFrom?.section == Section.organization && _organizationProjectFrom?.organization != name) {
        _organizationProjectFrom = null;
      }
      if (_organizationHostFrom?.section == Section.organization && _organizationHostFrom?.organization != name) {
        _organizationHostFrom = null;
      }
      widget.shell.checkOrganization(name);
    }
  }

  void _followTreeTool() {
    final place = widget.shell.place;
    if (place.section != Section.projects) {
      _organizationProject = null;
      _organizationProjectFrom = null;
    }
    if (place.section != Section.machines && place.section != Section.machine) {
      _organizationHost = null;
      _organizationHostFrom = null;
    }
    if (_treeTool == place.key) return;
    _treeTool = place.key;
    final section = place.machineSection;
    final machine = place.machine;
    if (section == null || machine == null || !widget.machines.all.contains(machine)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.shell.place.key == place.key) {
        unawaited(_readMachineSection(machine, section));
      }
    });
  }

  Future<void> _readMachineSection(Machine machine, MachineSection section) async {
    if (!mounted || !widget.machines.all.contains(machine)) return;
    final fleet = widget.machines.watching(machine);
    if (fleet == null) {
      _readOnceWatched(machine, section);
      return;
    }
    final tools = _toolsFor(machine);
    await fleet.untilAsked();
    if (!_stillWatching(machine, tools) || fleet.reachability != Reachability.connected) return;
    await tools.run(() async {
      switch (section) {
        case MachineSection.vault:
        case MachineSection.managing:
          await tools.vault.lookAt(fleet.backend, machine.name);
        case MachineSection.credentials:
          await tools.connections.lookAt(fleet.backend, machine.name);
        case MachineSection.agents:
          await tools.inventory.load(fleet.backend);
          if (_stillWatching(machine, tools)) await tools.authentication.look(fleet.backend);
        case MachineSection.health:
          await tools.readiness.look(fleet.backend);
        case MachineSection.tasks:
        case MachineSection.projects:
        case MachineSection.console:
          break;
      }
    });
    if (!_stillWatching(machine, tools)) return;
    final read = switch (section) {
      MachineSection.vault || MachineSection.managing => tools.vault.state != null && tools.vault.problem == null,
      MachineSection.credentials => tools.connections.problem == null,
      MachineSection.agents =>
        tools.inventory.asked && tools.inventory.problem == null && tools.authentication.problem == null,
      MachineSection.health => tools.readiness.health != null && tools.readiness.problem == null,
      _ => false,
    };
    if (mounted && read) {
      setState(
        () =>
            _sectionReadAt[ShellPlace(Section.machine, machine: machine, machineSection: section).key] = DateTime.now(),
      );
    }
  }

  Timer? _refreshing;
  int _refreshingEvery = -1;
  int _organizationPageRefresh = 0;

  /// Asks every machine again on its own, as often as the settings say; never when set to zero.
  void _keepRefreshing() {
    final every = widget.settings.refreshSeconds;
    if (every == _refreshingEvery) return;
    _refreshingEvery = every;
    _refreshing?.cancel();
    _refreshing = every <= 0
        ? null
        : Timer.periodic(Duration(seconds: every), (_) => unawaited(_refreshAll(quietly: true)));
  }

  /// Asks every answering machine again. Only the one open says so, and only when asked by hand.
  Future<void> _refreshAll({bool quietly = false}) =>
      quietly ? _forgeTrust.quietly(() => _readAll(quietly: true)) : _readAll();

  late final _forgeTrust = ForgeTrustAsking((host) => trustOrganizationForge(context, host));

  Future<void> _readAll({bool quietly = false}) {
    final identity = widget.identity;
    return WindowReadAll(widget.machines).readAll(
      quietly: quietly,
      loadIdentity: widget.shell.section == Section.organization && identity != null && !identity.busy
          ? identity.load
          : null,
      refreshOrganization: () async => _organization?.refresh(),
      organizationRead: () {
        // Each machine its Machine Admin is connected to is asked again, once, for every page that shows it.
        if (_organization?.view case final view?) _hostConnections?.askOnce(view, again: true);
        setState(() => _organizationPageRefresh++);
      },
      askForgeRecordsAgain: _forgeRecords.askAgain,
      reachPlanning: () {
        if (widget.planning?.client case final PlanningReach planning when planning.notReached != null) {
          unawaited(planning.reach());
        }
        unawaited(_blocks?.refresh());
      },
      readIdentitiesHere: () => unawaited(_hostRuns.readIdentitiesHere()),
      readHostAccessAgain: () async => widget.hostAccess?.readAgain(),
      actedOn: () => _fleet,
      readTheToolsVault: () async {
        final machine = _toolMachine;
        final fleet = widget.machines.watching(machine);
        if (fleet != null && fleet.reachability == Reachability.connected) {
          final tools = _toolsFor(machine);
          await tools.run(() => tools.vault.lookAt(fleet.backend, machine.name));
        }
      },
      stillThere: () => mounted,
    );
  }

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
    widget.shell.goTo(Section.attention);
  }

  Listenable? _blockRowsChanged;

  void _openBlockRows() {
    if (mounted) widget.shell.openAtStart(_blocks?.openAtStart ?? const []);
  }

  late final _blocks = switch (widget.blocks) {
    final blocks? => BlockShell(blocks, widget.machines, widget.settings),
    null => null,
  };

  /// The leave question under way, or null; only its own answer counts.
  Object? _blockLeave;
  bool _blockLeaveAnyway = false;
  bool _blockLeaveApproved = false;

  /// Asks the block whose page is shown before anything but another place of it takes its place.
  bool _beforeNavigation(Section destination, VoidCallback resume, {String? block}) {
    final here = widget.shell.place;
    final blocks = _blocks;
    if (blocks != null &&
        !_blockLeaveApproved &&
        here.section == Section.block &&
        !(destination == Section.block && block == here.block) &&
        blocks.asksToLeave(here)) {
      unawaited(_askTheBlock(blocks, here, resume));
      return false;
    }
    return _beforePlanningNavigation(destination, resume);
  }

  Future<void> _askTheBlock(BlockShell blocks, ShellPlace here, VoidCallback resume) async {
    final left = await _mayLeaveBlocks(() => blocks.mayLeave(context, here), closing: false);
    // The person may have gone elsewhere meanwhile: a late answer moves nobody.
    if (!left || !mounted || widget.shell.place.key != here.key) return;
    _blockLeaveApproved = true;
    try {
      resume();
    } finally {
      _blockLeaveApproved = false;
    }
  }

  /// Asks every block before the window closes.
  Future<bool> _confirmBlocks() async {
    final blocks = _blocks;
    return blocks == null || await _mayLeaveBlocks(() => blocks.mayClose(context), closing: true);
  }

  /// What [ask] answers, or the person where it failed to answer, or has not answered as they try again: a block that
  /// cannot answer loses nothing by itself and holds nobody for ever.
  Future<bool> _mayLeaveBlocks(Future<bool?> Function() ask, {required bool closing}) async {
    if (_blockLeave != null) return _leaveAnyway(closing: closing);
    final mine = _blockLeave = Object();
    bool? answer;
    try {
      answer = await ask();
    } finally {
      // One overtaken by the window's own question says nothing any more.
      if (!identical(_blockLeave, mine)) answer = false;
      if (identical(_blockLeave, mine)) _blockLeave = null;
    }
    if (!mounted) return false;
    return answer ?? await _leaveAnyway(closing: closing);
  }

  Future<bool> _leaveAnyway({required bool closing}) async {
    if (_blockLeaveAnyway) return false;
    _blockLeaveAnyway = true;
    _blockLeave = null;
    try {
      return await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              key: const Key('block-leave-anyway'),
              title: Text(closing ? 'Close the window?' : 'Leave the page?'),
              content: const Text(
                'A page was asked whether it may be left and gave no answer. What it has not saved is lost.',
              ),
              actions: [
                TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Stay')),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: Text(closing ? 'Close anyway' : 'Leave anyway'),
                ),
              ],
            ),
          ) ??
          false;
    } finally {
      _blockLeaveAnyway = false;
    }
  }

  bool _planningLeaveApproved = false;
  bool _planningLeaveAsked = false;

  bool _beforePlanningNavigation(Section destination, VoidCallback resume) {
    if (_planningLeaveApproved ||
        widget.shell.section != Section.planning ||
        destination == Section.planning ||
        !(_planning?.hasPendingMoves ?? false)) {
      return true;
    }
    if (_planningLeaveAsked) return false;
    _planningLeaveAsked = true;
    unawaited(() async {
      try {
        if (await confirmPlanningLeave(context, _planning!.pendingBoards) && mounted) {
          _planningLeaveApproved = true;
          try {
            resume();
          } finally {
            _planningLeaveApproved = false;
          }
        }
      } finally {
        _planningLeaveAsked = false;
      }
    }());
    return false;
  }

  /// Stops setup still renting, preserves remote work, and releases this window's forwards.
  Future<AppExitResponse> _letGo() async {
    if (_planningLeaveAsked) return AppExitResponse.cancel;
    final leaves = await WindowLeaving(widget.machines).letGo(
      confirmPlanning: () async {
        _planningLeaveAsked = true;
        try {
          final planning = _planning;
          return planning == null || await confirmPlanningLeave(context, planning.pendingBoards, quitting: true);
        } finally {
          _planningLeaveAsked = false;
        }
      },
      confirmBlocks: _confirmBlocks,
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

  void _moveKeyboard() {
    if (!mounted) return;
    // A session on screen holds the keyboard as much as anything opened over the frame.
    final open = widget.shell.anythingOpen || (widget.sessions.any && _runningIsShown);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (open) {
        _openedFocus.requestFocus();
      } else if (!_frameFocus.hasFocus) {
        _frameFocus.requestFocus();
      }
    });
  }

  Machine? get _machinePlaceOwner {
    final place = widget.shell.place;
    final machine = place.machine;
    return place.section == Section.machine &&
            machine != null &&
            widget.machines.all.contains(machine) &&
            !_hostRuns.preparing.any((run) => run.name == machine.name)
        ? machine
        : null;
  }

  List<Command> _commands() {
    final machine = _machinePlaceOwner;
    final scoped = <String, Command>{
      if (machine != null)
        for (final command in [..._machineMenu(on: machine), _machinePanic(machine)]) command.id: command,
    };
    final all = [
      ..._unscopedCommands(),
      if (_planning case final planning?) ...planningCommands(planning, _planningHost),
      ...?_blocks?.commands,
    ];
    final ids = all.map((command) => command.id).toSet();
    return [
      for (final command in all) scoped[command.id] ?? _commandForItem(command).unless(_itemScopeProblem(command)),
      for (final command in scoped.values)
        if (!ids.contains(command.id)) command,
    ];
  }

  Command _commandForItem(Command command) {
    if (command.id != 'project.default' ||
        widget.shell.section != Section.project ||
        widget.shell.itemProject != defaultProject ||
        widget.shell.itemMachine != widget.machines.current) {
      return command;
    }
    final project = projectsOnMachine(
      widget.machines,
      widget.machines.current,
    ).singleWhere((project) => project.name == defaultProject);
    return _pageProjectCommands(
      widget.machines.current,
      project,
    ).singleWhere((command) => command.id == 'project.default');
  }

  String? _itemScopeProblem(Command command) {
    final scoped =
        {
          Home.machineTitle,
          Home.machineMenu,
          Home.projectMenu,
          Home.repositoryRow,
          Home.startTile,
          Home.templateTile,
        }.contains(command.home) ||
        command.id == 'project.default' ||
        command.id == 'detail.open' ||
        command.id.startsWith('work.') ||
        command.id.startsWith('vault.') ||
        command.id.startsWith('machine.') ||
        command.id.startsWith('agents.');
    if (scoped &&
        {Section.machine, Section.project}.contains(widget.shell.section) &&
        widget.shell.itemMachine != null &&
        (_pageMachine(widget.shell.itemMachine!) != widget.machines.current ||
            _hostRuns.preparing.any((run) => run.name == widget.shell.itemMachine!.name))) {
      return 'Open this machine again before running its commands.';
    }
    if (scoped &&
        widget.shell.section == Section.project &&
        widget.shell.itemProject != null &&
        widget.shell.itemProject != _fleet?.selectedProject?.name &&
        !(widget.shell.itemProject == defaultProject && _fleet?.selectedProject == null)) {
      return 'Open this project again before running its commands.';
    }
    return null;
  }

  List<Command> _unscopedCommands() => commandsFor(
    selectedProjectWaits: switch (_fleet?.selectedProject?.name) {
      final name? => _waitWhyNot(widget.machines.current, name),
      null => null,
    },
    viewActions: [
      ..._viewActions(),
      ..._organizationFactsCommands(),
      myKeyCommand(open: () => _chooseTreePlace(const ShellPlace(Section.cards), false)),
      for (final (name, path) in _blocks?.logFiles ?? const <(String, String)>[])
        Command(
          id: 'log.block $name $path',
          label: 'Open the log of $name: $path',
          group: logsGroup,
          home: Home.appBar,
          run: () => unawaited(_openTheLog('the log of $name', path)),
        ),
      ...logCommands(
        windowsLog: windowLogFile(desk),
        plannersLog: _plannersLog,
        open: (what, path) => unawaited(_openTheLog(what, path)),
        level: widget.settings.logLevel.value,
        choose: (level) {
          unawaited(widget.settings.setLogLevel(level));
          unawaited(_tellTheBlocksLevel(level));
        },
        plannersLevel: _plannersLevel?.level,
        plannersProblem: _plannersLevel?.problem,
      ),
    ],
    fleet: _fleet,
    machine: widget.machines.current,
    hostRuns: _hostRuns,
    hostActions: [
      ..._hostCommands(widget.machines.current),
      for (final run in _hostRuns.preparing) ..._preparationCommands(run),
    ],
    canForget: widget.machines.all.length > 1 && !widget.machines.current.isAlwaysListed,
    shell: widget.shell,
    settings: widget.settings,
    operations: widget.operations,
    notifications: widget.notifications,
    templates: widget.templates,
    openFinder: _openFinder,
    checkWorkCanStart: _checkWorkCanStart,
    askToRemove: _askToRemove,
    askWhichLog: _askWhichLog,
    openSession: _openSession,
    openDetail: _openWork,
    continueTheWork: _continueTheWork,
    recreate: _recreate,
    nameTheWork: _nameTheWork,
    widenTheWork: (_) => _widenTheWork(),
    enforceOnTheWork: (_) => _enforceOnTheWork(),
    narrowTheWork: (_) => _narrowTheWork(),
    talkForTheWork: _talkForTheWork,
    roomOfTheWork: _roomOfTheWork,
    tellTheWork: (task) => unawaited(_tellTheWork(task)),
    handInTo: (task) => unawaited(_handInTo(task)),
    takeBackFrom: (task) => unawaited(_takeBackFrom(task)),
    refreshFromItsSource: (task) => unawaited(_refreshFromItsSource(task)),
    certifyAgain: (task) => unawaited(_certifyAgain(task)),
    unlockTheVault: _canUnlockHere ? () => unawaited(_unlockHere()) : null,
    openTheGate: _openTheGate,
    openEgress: _openEgress,
    removeWhatWasBuilt: _removeWhatWasBuilt,
    whyNoRemoval: _whyNoRemoval(widget.machines.current, _fleet?.selectedProject?.name ?? ''),
    clearTheProject: _clearTheProject,
    startTheAgents: switch (_fleet?.selectedProject?.project.name) {
      final name? => () => unawaited(_startTheAgents(name)),
      null => null,
    },
    checkTheMachine: _checkTheMachine,
    startThenCheck: () => unawaited(_startThenCheck()),
    showTheProviders: _showTheProviders,
    prepareTheProject: _prepareTheProject,
    showTheForges: _showTheForges,
    showTheBackups: _showTheBackups,
    syncTheUpstream: _syncTheUpstream,
    startWork: _startWork,
    showTheMessages: () => unawaited(_showTheMessages()),
    openItsForge: () => unawaited(_openItsForge()),
    itsForgeIsMissing: _itsForgeIsMissing(),
    showTheDefault: () => unawaited(_showTheDefault()),
    showAgents: _showAgents,
    showTheVault: _showTheVault,
    showConnections: () => unawaited(_showConnections()),
    showDestinations: _showDestinations,
    startFromTemplate: _startFromTemplate,
    stopEverything: _stopEverything,
    stopEverywhere: _stopEverywhere,
    watchAnotherMachine: _addAMachine,
    prepareServer: _openPrepare,
    startTheDaemon: () => unawaited(_startTheDaemon()),
    stopTheDaemon: () => unawaited(_stopTheDaemon()),
    forget: _forget,
    clearTheMachine: _clearTheMachine,
    showAbout: _showAbout,
    refreshAll: () => unawaited(_refreshAll()),
    anyAnswering: widget.machines.all.any(
      (each) => widget.machines.watching(each)?.reachability == Reachability.connected,
    ),
    vault: _vault,
    actOnTheVault: (act) => unawaited(_actOnTheVault(act)),
    askKeepResolved: () => unawaited(_askKeepResolved()),
    askTheWorkUser: () => unawaited(_askTheWorkUser()),
    addAUser: () => unawaited(_addAUser()),
    unlockWithThePassphrase: _canUnlockHere ? () => unawaited(_unlockHere()) : null,
    makeTheVault: _canMakeHere ? () => unawaited(_makeTheVault()) : null,
  );

  /// The planner's log as the planner names it now, which Options shows.
  String? get _plannersLogNow => switch (widget.planning?.client) {
    final NamesItsLog planner => planner.log,
    _ => null,
  };

  String? _plannersLog;

  /// The level the planner's log is at, as it answered the window's, and why it did not take it.
  ({LogLevel? level, String? problem})? get _plannersLevelNow => switch (widget.planning?.client) {
    final TakesTheLogLevel planner => (level: planner.plannerLevel, problem: planner.levelProblem),
    _ => null,
  };

  ({LogLevel? level, String? problem})? _plannersLevel;

  /// Builds Options anew once the planner names another log, as when it is found after the window started, or answers
  /// another level.
  /// The program of the planner the window started, as last seen; null while the planner that answers is not one.
  String? _plannerStarted;

  /// Opens Planning's info once for each start of a planner by the window, where it says so: a person who saw the
  /// info before learns that the planner answering is not their own. Closed, it stays closed until the next start.
  void _plannerStartChanged() {
    final now = switch (widget.planning?.client) {
      StartedItsPlanner(:final startedProgram) => startedProgram,
      _ => null,
    };
    if (!mounted || now == _plannerStarted) return;
    _plannerStarted = now;
    if (now != null) widget.settings.setExplanationOpen('planning', open: true);
  }

  void _plannersLogChanged() {
    final now = _plannersLogNow;
    final level = _plannersLevelNow;
    if (!mounted || (now == _plannersLog && level == _plannersLevel)) return;
    setState(() {
      _plannersLog = now;
      _plannersLevel = level;
    });
  }

  /// Tells every block the level the person chose, and says where one keeps another.
  Future<void> _tellTheBlocksLevel(LogLevel level) async {
    for (final words in await _blocks?.chooseLevel(WindowBlockHost.levelOf(level)) ?? const <String>[]) {
      if (mounted) _say(words);
    }
  }

  /// Opens a log and says what came of it where every page shows it, since not every page has a status line.
  Future<void> _openTheLog(String what, String? path) async {
    final words = await openTheLog(what, path);
    if (!mounted) return;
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

  UnattendedRun? get _openedRun => switch (widget.shell.opened) {
    OperationOpened(:final id) => _runs[id],
    _ => null,
  };

  List<Command> _viewActions() {
    final signIn = switch (widget.shell.opened) {
      OperationOpened(:final id) => _signInsAfterAFailedStart[id],
      _ => null,
    };
    final signingIn = <Command>[
      if (signIn != null) ...[signInCommand(signIn), importTheSignInCommand(signIn), signInAnywayCommand(signIn)],
    ];
    final run = _openedRun;
    if (run != null) {
      return [
        leaveWorkCommand(widget.shell.close, unavailable: run.operation.running ? 'the start is still running' : null),
        _restartCommand(run),
        ...signingIn,
      ];
    }
    return signingIn;
  }

  Command _restartCommand(UnattendedRun run) => restartRunCommand(
    task: run.task,
    open: () => unawaited(_restartTheRun(run)),
    unavailable: run.operation.running
        ? 'the start is still running'
        : run.operation.failed
        ? 'the start failed'
        : !widget.machines.all.contains(run.machine)
        ? 'the machine is no longer watched'
        : notAnswering(run.fleet) ?? StartWork.whyNot(run.configuration),
  );

  Future<void> _restartTheRun(UnattendedRun run) async {
    final task = run.task;
    final project = run.configuration;
    final fleet = run.fleet;
    if (task == null || project == null || fleet == null || !_restartCommand(run).available) return;
    widget.machines.select(run.machine);
    fleet.selectProject(project.name);
    widget.starting.publishedHostKeys = _publishedHostKeys;
    widget.starting.runningElsewhere = _runningElsewhere(project.name);
    unawaited(widget.starting.restartFrom(fleet.backend, project, task));
    await _offerToStart();
  }

  /// The menu belongs to its named machine, including its availability reasons and delayed actions.
  List<Command> _machineMenu({Machine? on}) {
    final machine = on ?? widget.machines.current;
    final fleet = widget.machines.watching(machine);
    final vault = _toolsFor(machine).vault;
    final commands = machineCommands(
      fleet: fleet,
      machine: machine,
      hostRuns: _hostRuns,
      hostActions: _hostCommands(machine),
      canForget: widget.machines.all.length > 1 && !machine.isAlwaysListed,
      reachedOverSsh: machine.needsATunnel,
      canStart: machine.canBeStartedHere,
      checkTheMachine: () => unawaited(_checkTheMachine(on: machine)),
      startThenCheck: () => unawaited(_startThenCheck(on: machine)),
      showTheProviders: () => unawaited(_showTheProviders(on: machine)),
      showTheVault: () => unawaited(_showTheVault(on: machine)),
      showConnections: () => unawaited(_showConnections(on: machine)),
      showDestinations: () => _showDestinations(on: machine),
      showAgents: () => unawaited(_showAgents(on: machine)),
      startTheDaemon: () => unawaited(_startTheDaemon(on: machine)),
      stopTheDaemon: () => unawaited(_stopTheDaemon(on: machine)),
      forget: () => unawaited(_forget(on: machine)),
      clearTheMachine: () => unawaited(_clearTheMachine(on: machine)),
      vault: vault,
      actOnTheVault: (act) => unawaited(_actOnTheVault(act, on: machine)),
      addAUser: () => unawaited(_addAUser()),
      unlockWithThePassphrase: unlockCommandFor(machine) != null ? () => unawaited(_unlockMachine(machine)) : null,
      makeTheVault: makeCommandFor(machine) != null ? () => unawaited(_makeTheVault(on: machine)) : null,
    );
    return [
      for (final command in commands)
        if (command.id == 'fleet.refresh')
          Command(
            id: command.id,
            label: command.label,
            group: command.group,
            home: command.home,
            shortcut: command.shortcut,
            submenu: command.submenu,
            danger: command.danger,
            run: () => unawaited(_refreshMachine(machine)),
            unavailable: command.unavailable,
          )
        else
          command,
    ];
  }

  Future<void> _refreshMachine(Machine machine) async {
    if (!mounted || !widget.machines.all.contains(machine)) return;
    final fleet = widget.machines.watching(machine);
    if (fleet == null) return _notWatchedYet(machine);
    final tools = _toolsFor(machine);
    await fleet.refresh();
    if (!_stillWatching(machine, tools) || fleet.reachability != Reachability.connected) return;
    await tools.run(() => tools.vault.lookAt(fleet.backend, machine.name));
  }

  Command _machinePanic(Machine machine) => Command(
    id: 'machine.panic',
    label: 'Stop everything on this machine',
    group: 'Machine',
    home: Home.machineTitle,
    danger: true,
    shortcut: const SingleActivator(LogicalKeyboardKey.period, control: true, shift: true),
    unavailable: notAnswering(widget.machines.watching(machine)),
    run: () => unawaited(_stopEverything(on: machine)),
  );

  Widget _vaultButtonsFor(Machine machine, FleetModel fleet, Vault vault) => VaultButtons(
    vault: vault,
    onLock: fleet.reachability == Reachability.connected
        ? () => unawaited(_actOnTheVault(vault.lockDoes, on: machine))
        : null,
    onOpenWithThePassphrase: fleet.reachability == Reachability.connected && unlockCommandFor(machine) != null
        ? () => unawaited(_unlockMachine(machine))
        : null,
    onMakeIt: fleet.reachability == Reachability.connected && makeCommandFor(machine) != null
        ? () => unawaited(_makeTheVault(on: machine))
        : null,
  );

  List<Command> _hostCommands(Machine machine) {
    final run = _hostRuns.of(machine.hostProject);
    return [
      if (widget.machines.all.contains(machine) && !machine.isAlwaysListed)
        connectionCommand(
          machine: machine,
          run: () => unawaited(
            machine.disconnected ? widget.machines.reconnect(machine) : widget.machines.disconnect(machine),
          ),
        ),
      if (widget.machines.all.contains(machine) &&
          machine.kind == 'host' &&
          widget.settings.hostUp(machine.hostProject) != null)
        runHostSetupAgainCommand(project: machine.hostProject, hostRuns: _hostRuns),
      if (run != null)
        hostProtocolCommand(project: run.project, open: () => unawaited(_openHostRun(run)), home: Home.machineMenu),
      ...hostMachineCommands(
        machine: machine,
        settings: widget.settings,
        hostRuns: _hostRuns,
        takeDown: () => unawaited(_takeDown(machine)),
        giveUp: (host) => unawaited(_giveUpHost(host)),
      ),
    ];
  }

  List<Command> _preparationCommands(HostPreparation run) => [
    run.needsYou && !run.ready
        ? hostPreparationCommand(project: run.project, open: () => unawaited(_openHostRun(run)), home: Home.machineRow)
        : hostProtocolCommand(project: run.project, open: () => unawaited(_openHostRun(run))),
    ...hostRecoveryCommands(
      run: run,
      access: _hostRuns.hostAccess,
      goOn: () => unawaited(_hostRuns.resume(run)),
      takeDown: () => unawaited(
        openHostTakeDownDialog(
          context,
          project: run.project,
          machines: widget.machines,
          settings: widget.settings,
          hostRuns: _hostRuns,
          readHostProgress: _readHostProgress,
          openTerminal: widget.sessions.openTerminal,
          removeFromOrganization: _removeFromOrganization,
        ),
      ),
    ),
  ];

  /// Gives [host] up for good in a terminal of this computer, and says what came of it with each key.
  Future<void> _giveUpHost(String host) => giveHostUp(
    context,
    host: host,
    // Read afresh: a link is a button only on the forge the organization names now.
    centralForge: () async => (await _organization?.source.read())?.address,
    openLink: (link) => unawaited(desk.open('$link')),
    open: widget.sessions.openTerminal,
    begin: () => _hostRuns.beginGiveUp(host),
    done: (outcome) => _hostRuns.endGiveUp(host, allGone: outcome.allGone),
  );

  /// The vault state this computer's list of kept host identities was last read for.
  bool? _identitiesReadFor;

  /// Reads the kept host identities again whenever this computer's vault opens or shuts, wherever that was done: what
  /// it keeps can be said only while it is open. A read that failed is tried again at the next look at the vault.
  void _thisVaultChanged(MachineTools tools) {
    final state = tools.vault.state;
    if (!mounted || state == null) return;
    final failed = state.readable && _hostRuns.identitiesHere == null;
    if (_identitiesReadFor == state.readable && !failed) return;
    _identitiesReadFor = state.readable;
    unawaited(_hostRuns.readIdentitiesHere());
  }

  Future<void> _takeDown(Machine machine) async {
    await openHostTakeDownDialog(
      context,
      project: machine.hostProject,
      machines: widget.machines,
      settings: widget.settings,
      hostRuns: _hostRuns,
      readHostProgress: _readHostProgress,
      openTerminal: widget.sessions.openTerminal,
      removeFromOrganization: _removeFromOrganization,
    );
    if (mounted && !widget.machines.all.contains(machine)) widget.shell.goTo(Section.machines);
  }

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

  /// A machine's row under *Organization*: with nothing kept here, the organization's card is what it goes by.
  Command _takeOffCommand(OrganizationHost host) {
    final access = _hostRuns.hostAccess!;
    final kept = widget.settings.hostUp(host.name);
    return organizationCommand(
      id: 'takeOff/${host.name}',
      label: kept?.isRental == true ? 'Return this rental…' : 'Take Porelo off this machine…',
      danger: true,
      unavailable: access.whyNotTakeDown(host.name) ?? (kept == null ? access.whatTakingOffLacks(host) : null),
      run: () => unawaited(
        openHostTakeDownDialog(
          context,
          project: host.name,
          machines: widget.machines,
          settings: widget.settings,
          hostRuns: _hostRuns,
          fromTheCard: kept == null ? access.takingOffRecord(host) : null,
          readHostProgress: _readHostProgress,
          openTerminal: widget.sessions.openTerminal,
          removeFromOrganization: _removeFromOrganization,
        ),
      ),
    );
  }

  /// A project card's menu, judged for that project and run with it selected.
  List<Command> _projectMenu(ProjectOnScreen project, {Machine? on}) => <Command>[
    for (final command in projectCommands(
      project: project,
      settings: widget.settings,
      fleet: on == null ? _fleet : widget.machines.watching(on),
      hostRuns: _hostRuns,
      notifications: widget.notifications,
      openTheGate: _openTheGate,
      openEgress: _openEgress,
      prepareTheProject: _prepareTheProject,
      syncTheUpstream: _syncTheUpstream,
      showTheBackups: _showTheBackups,
      checkWorkCanStart: _checkWorkCanStart,
      removeWhatWasBuilt: _removeWhatWasBuilt,
      whyNoRemoval: _whyNoRemoval(on ?? widget.machines.current, project.name),
      clearTheProject: _clearTheProject,
      showTheMessages: () => unawaited(_showTheMessages()),
      openItsForge: () => unawaited(_openItsForge()),
      itsForgeIsMissing: _itsForgeIsMissing(project),
      showTheDefault: () => unawaited(_showTheDefault()),
      startTheAgents: () => unawaited(_startTheAgents(project.name)),
      waits: _waitWhyNot(on ?? widget.machines.current, project.name),
    ))
      // Run on the project's own machine, with it chosen there: a row on Projects can be another
      // machine's than the one acted on.
      command.after(() {
        if (on != null) widget.machines.select(on);
        if (_fleet case final fleet?) {
          fleet.selectProject(project.name);
        } else {
          _notWatchedYet();
        }
      }),
  ];

  /// A tile's actions, judged on the tile's own machine and run with its work selected there.
  List<Command> _tileActions(Tile tile) => <Command>[
    seeItsDetailsCommand(run: _openWork).after(() => _actOn(tile)),
    for (final command in workCommands(
      task: tile.task,
      fleet: tile.fleet,
      machine: tile.machine,
      askToRemove: _askToRemove,
      askWhichLog: _askWhichLog,
      openSession: _openSession,
      continueTheWork: _continueTheWork,
      recreate: _recreate,
      nameTheWork: _nameTheWork,
      widenTheWork: (_) => _widenTheWork(),
      enforceOnTheWork: (_) => _enforceOnTheWork(),
      narrowTheWork: (_) => _narrowTheWork(),
      talkForTheWork: _talkForTheWork,
      roomOfTheWork: _roomOfTheWork,
      tellTheWork: (task) => unawaited(_tellTheWork(task)),
      handInTo: (task) => unawaited(_handInTo(task)),
      takeBackFrom: (task) => unawaited(_takeBackFrom(task)),
      refreshFromItsSource: (task) => unawaited(_refreshFromItsSource(task)),
      certifyAgain: (task) => unawaited(_certifyAgain(task)),
      unlockTheVault: _unlockFor(tile.machine),
    ))
      command.after(() => _actOn(tile)),
  ];

  /// Makes a tile's machine and work the ones being acted on, **and changes nothing about where
  /// somebody is**: acting on work from Running leaves Running on screen, and from a project that
  /// project. Reported: a session opened from Running and put away came
  /// back to the work's project, because acting narrowed to it.
  void _actOn(Tile tile) {
    widget.machines.select(tile.machine);
    final task = tile.task;
    if (task != null) tile.fleet.selectTask(task.name);
  }

  /// The project [work] belongs to, as this machine lists it, without selecting it.
  ProjectOnScreen? _projectOf(Task work) =>
      _fleet?.projects.where((project) => project.name == work.project).firstOrNull;

  /// Goes to where a tile's work lives: its machine, its project, the work itself.
  void _select(Tile tile) {
    widget.machines.select(tile.machine);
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
    widget.shell.goTo(Section.work);
  }

  /// Opens what is waiting at a project's gate: [work]'s own, or the selected project's.
  Future<void> _openTheGate([Task? work]) async {
    final fleet = _fleet;
    if (fleet == null) return _notWatchedYet();
    final project = (work == null ? fleet.selectedProject : _projectOf(work))?.project;
    if (project == null) return;
    widget.shell.openGate();
    await widget.gate.lookAt(fleet.backend, project);
  }

  /// Clears the selected project from the machine, and the machine's keys for it at the forge.
  Future<void> _clearTheProject() async {
    final fleet = _fleet;
    if (fleet == null) return _notWatchedYet();
    final project = fleet.selectedProject;
    if (project == null) return;
    await openClearing(
      context,
      MachineClearing(fleet.backend, _forges, machineName: widget.machines.current.name, project: project.name),
    );
    unawaited(fleet.refresh(quietly: true));
  }

  Future<void> _openHostRun(HostPreparation run) => openHostRunDialog(
    context,
    run: run,
    hostRuns: _hostRuns,
    machines: widget.machines,
    settings: widget.settings,
    openTerminal: widget.sessions.openTerminal,
    onEnterKeyAgain: (run) => unawaited(_prepareOnce(startingOver: run)),
  );

  /// Clears the machine and removes its trusted message signer from its projects.
  Future<void> _clearTheMachine({Machine? on}) async {
    final machine = on ?? widget.machines.current;
    if (!mounted || !widget.machines.all.contains(machine)) return;
    final fleet = widget.machines.watching(machine);
    if (fleet == null) return _notWatchedYet(machine);
    await openClearing(context, MachineClearing(fleet.backend, _forges, machineName: machine.name));
    if (mounted && widget.machines.all.contains(machine)) unawaited(fleet.refresh(quietly: true));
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

  Future<void> _previewProjectRemoval(FleetModel fleet, String project) async {
    widget.deleting.letItBe();
    unawaited(widget.deleting.consider(fleet.backend, project));
    await openProjectDeletion(
      context,
      deleting: widget.deleting,
      onRemove: ({required force}) => _remove(fleet, force: force),
    );
    widget.deleting.letItBe();
  }

  /// Removes it, and refreshes the list so what is on screen is what is there.
  Future<void> _remove(FleetModel fleet, {required bool force}) async {
    // Found before the removal: the machine may be watched by another fleet once it is done.
    final on = widget.machines.all.where((each) => widget.machines.watching(each) == fleet).firstOrNull;
    await widget.deleting.remove(fleet.backend, force: force);
    final said = widget.deleting.words;
    if (said.isNotEmpty) fleet.say(said);
    if (widget.deleting.removed) {
      final project = widget.deleting.project;
      _organization?.readAnswersAgain();
      await fleet.refresh();
      // The planner keeps planning a project another watched machine still lists.
      if (project != null && !plannedProjects(widget.machines).contains(project)) await _plannerForgets(project);
      if (project != null && on != null) await _blocksForget(on, project);
    }
  }

  /// Tells the building blocks that [project] on [machine] is gone, and says what each answers.
  Future<void> _blocksForget(Machine machine, String project) async {
    for (final words in await _blocks?.forget(machine.name, project) ?? const <String>[]) {
      if (mounted) _say(words, on: machine);
    }
  }

  /// Tells the planner [project] is gone, and says in the status line what the person should know of it.
  Future<void> _plannerForgets(String project) async {
    if (widget.planning?.client case final ForgetsProjects planner) {
      final said = await planner.forgetProject(project);
      if (said != null && mounted) _say(said);
    }
  }

  /// Asks whether this machine can run anything, and shows what it said. Asked, never polled.
  Future<void> _checkTheMachine({Machine? on}) async {
    _goToMachineSection(MachineSection.health, on: on);
  }

  /// The person's forge login: the one the app was given, or the token this instance was started with, otherwise the
  /// platform's own keychain.
  late final ForgeConnection _forges =
      widget.forges ??
      ForgeConnection(
        EnvironmentForgeTokens(desk.environment, PlatformForgeTokens()),
        entries: _ForgesInSettings(widget.settings),
        openTerminal: widget.sessions.openTerminal,
      );

  /// Makes the forges set up here known to every watched machine whose list of work was read.
  late final ForgeRecords _forgeRecords = ForgeRecords(
    forges: _forges,
    machines: () => [
      for (final machine in widget.machines.all)
        if (widget.machines.watching(machine) case final fleet? when fleet.listRead)
          (name: machine.name, backend: fleet.backend),
    ],
  );

  /// The names of the machines watched now.
  List<String> get _watchedNames => [
    for (final machine in widget.machines.all)
      if (widget.machines.watching(machine) != null) machine.name,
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

  Future<void> _askTheDefault({Future<void> Function(String repository, CheckoutHere? checkout)? onStartWork}) async {
    // The machine that was asked: a project its first start names is that machine's, whichever is selected by then.
    final asked = widget.machines.current;
    final fleet = _fleet;
    if (fleet == null) return _notWatchedYet(asked);
    return showTheDefault(
      context,
      machine: fleet.backend,
      machineName: widget.machines.current.name,
      pickAtAForge: () async {
        ({ForgeRepository repository, Forge forge})? picked;
        await showRepositories(
          context,
          _forges,
          machine: fleet.backend,
          machineName: widget.machines.current.name,
          usedBy: _usedBy,
          onPick: (repository, forge) => picked = (repository: repository, forge: forge),
        );
        return picked;
      },
      onStartWork: onStartWork,
      thisComputer: asked.isThisComputer,
      onStartProject: (project, notes, checkout) async {
        if (widget.machines.current != asked) widget.machines.select(asked);
        await _startWorkIn(project, notes: notes, checkout: checkout);
      },
    );
  }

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
  Future<void> _openItsForge() async {
    final fleet = _fleet;
    if (fleet == null) return _notWatchedYet();
    await ProjectForge(_forges).open(
      fleet,
      organization: _organization,
      machineName: () => widget.machines.current.name,
      stillThere: () => mounted,
      show: (binding) => showProjectForge(context, binding),
    );
  }

  /// [of]'s conversation, or the selected project's: where it is, whether it can carry messages, and joining it.
  Future<void> _showTheMessages({ProjectOnScreen? of}) async {
    final fleet = _fleet;
    if (fleet == null) return _notWatchedYet();
    final asked = of ?? fleet.selectedProject;
    if (asked == null) return;
    var project = asked;
    // A carried project's room is set up first, which takes the project here; it opens once it can carry messages.
    if (project.project.carried && project.project.messages?.ready == false) {
      final machine = fleet.backend;
      final said = machine is SetsUpRooms
          ? await setUpRoom(machine as SetsUpRooms, project.name)
          : const RoomSetUp(ready: false, words: "This machine's Porelo cannot set up a room before the first task.");
      // Another machine chosen meanwhile is another page: this room is not opened over it.
      if (!mounted || _fleet != fleet) return;
      if (!said.ready) return fleet.say(said.words);
      await fleet.refresh(quietly: true);
      if (!mounted || _fleet != fleet) return;
      final name = project.name;
      final again = fleet.projects.where((each) => each.name == name).firstOrNull;
      if (again == null) return fleet.say("$name's room is set up, but the project is no longer listed here.");
      project = again;
    }
    await showProjectMessages(
      context,
      backend: fleet.backend,
      machine: widget.machines.current,
      project: project.project,
      forwards: _homeservers,
      settings: widget.settings,
      // The organization's project admits only its own logins to its room, as the machine refuses any other.
      admission: () => roomAdmission(
        project.name,
        machine: widget.machines.current,
        organizationRead: _organization == null || _organization.noOrganization || _organization.view != null,
        view: _organization?.view,
        problem: _organization?.problem,
      ),
      admissionChanges: _organization,
      // A host's homeserver is this computer's forward to it: Element goes there only while the connection is up.
      hostReached: switch (widget.machines.current) {
        final host when host.hostCard != null => () => widget.machines.tunnels.of(host)?.state == TunnelState.up,
        _ => null,
      },
      hostChanges: widget.machines.tunnels,
    );
  }

  /// Shows what has been backed up of the selected project.
  ///
  /// [repository] is one of the project's; without one, the project's own.
  Future<void> _showTheBackups({String? repository}) async {
    final fleet = _fleet;
    if (fleet == null) return _notWatchedYet();
    final project = fleet.selectedProject;
    if (project == null) return;
    widget.shell.openBackups();
    await widget.backups.look(fleet.backend, project.name, repository: repository);
  }

  /// Restores the mirror from the backup being considered, and says what that did.
  Future<void> _restoreTheMirror({required bool force, Machine? on}) async {
    final fleet = widget.machines.watching(on ?? widget.machines.current);
    if (fleet == null) return _notWatchedYet(on ?? widget.machines.current);
    await widget.backups.restore(fleet.backend, force: force);
    final said = widget.backups.restoreWords;
    if (said.isNotEmpty) fleet.say(said);
  }

  /// Asks the upstream how far behind this project is, now.
  ///
  /// [repository] is one of the project's; without one, the project's own.
  Future<void> _syncTheUpstream({String? repository}) async {
    final fleet = _fleet;
    if (fleet == null) return _notWatchedYet();
    final project = fleet.selectedProject;
    if (project == null) return;
    final said = await widget.backups.syncFor(
      fleet.backend,
      project.name,
      repository: repository,
      joinedHost: widget.machines.current.hostCard != null,
    );
    // Refreshed first: a refresh announces itself, and the answer should be said last.
    await fleet.refresh();
    if (said.isNotEmpty) fleet.say(said);
  }

  /// Removes the backup being considered, and says what that did.
  Future<void> _removeTheBackup({Machine? on}) async {
    final fleet = widget.machines.watching(on ?? widget.machines.current);
    if (fleet == null) return _notWatchedYet(on ?? widget.machines.current);
    await widget.backups.remove(fleet.backend);
    final said = widget.backups.words;
    if (said.isNotEmpty) fleet.say(said);
  }

  /// Shows how the current machine connects out.
  Future<void> _showConnections({Machine? on}) async {
    _goToMachineSection(MachineSection.credentials, on: on);
  }

  void _showDestinations({Machine? on}) {
    final machine = on ?? widget.machines.current;
    _goToMachineSection(MachineSection.credentials, on: machine);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final there = _destinationCards[machine]?.currentContext;
      if (there != null && there.mounted) unawaited(Scrollable.ensureVisible(there));
    });
  }

  /// Asks step by step what to declare, declares it, and brings its value to the machine the way
  /// the wizard settled on. What stays on the view afterwards is the way to try the value again.
  Future<void> _addAConnection({String match = '', Machine? on}) async {
    final machine = on ?? widget.machines.current;
    if (!mounted || !widget.machines.all.contains(machine)) return;
    final fleet = widget.machines.watching(machine);
    if (fleet == null) return _notWatchedYet(machine);
    final tools = _toolsFor(machine);
    await _machineActions.addAConnection(
      machine,
      fleet: fleet,
      tools: tools,
      stillWatching: () => _stillWatching(machine, tools),
      ask: (check) => askForAConnection(
        context,
        match: match,
        keys: fleet.backend.sshKeys,
        check: check,
        pick: widget.pickAFile,
        keysAt: widget.machines.setup.sshDirectory,
        makeTheVault: makeCommandFor(machine) != null ? () => _makeTheVault(on: machine) : null,
        openTheVault: unlockCommandFor(machine) != null ? () => _unlockMachine(machine) : null,
      ),
    );
  }

  /// Stores the declared value by typing it into a terminal on the machine, then reads again.
  Future<void> _storeInATerminal({Machine? on}) async {
    final machine = on ?? widget.machines.current;
    if (!mounted || !widget.machines.all.contains(machine)) return;
    final fleet = widget.machines.watching(machine);
    if (fleet == null) return _notWatchedYet(machine);
    final tools = _toolsFor(machine);
    await _machineActions.storeInATerminal(
      machine,
      fleet: fleet,
      tools: tools,
      stillWatching: () => _stillWatching(machine, tools),
    );
  }

  /// Sends a key to the declared store command on its standard input: a file of this computer's,
  /// read at the moment it is sent, or what was pasted. Answers why nothing was stored, or null once it was.
  Future<String?> _sendAKey({String? file, String? pasted, Machine? on}) async {
    final machine = on ?? widget.machines.current;
    if (!mounted || !widget.machines.all.contains(machine)) return 'This machine is no longer watched.';
    final fleet = widget.machines.watching(machine);
    if (fleet == null) return '${machine.name} is not answering yet, as it is being opened, so nothing was sent.';
    final tools = _toolsFor(machine);
    return _machineActions.sendAKey(
      machine,
      fleet: fleet,
      tools: tools,
      stillWatching: () => _stillWatching(machine, tools),
      file: file,
      pasted: pasted,
    );
  }

  /// Makes the current machine's vault by a passphrase chosen in a terminal there, then asks the
  /// machine whether it is there — the terminal's exit code is not the verdict.
  Future<void> _makeTheVault({Machine? on}) async {
    final machine = on ?? widget.machines.current;
    if (!mounted || !widget.machines.all.contains(machine)) return;
    final fleet = widget.machines.watching(machine);
    if (fleet == null) return _notWatchedYet(machine);
    final tools = _toolsFor(machine);
    await _machineActions.makeTheVault(
      machine,
      fleet: fleet,
      tools: tools,
      stillWatching: () => _stillWatching(machine, tools),
    );
  }

  /// Whether the current machine's own `porelo` can be reached for a terminal.
  bool get _canUnlockHere => unlockCommandFor(widget.machines.current) != null;

  /// Whether the current machine's vault can be made here: never a rented server's, which its setup makes.
  bool get _canMakeHere => makeCommandFor(widget.machines.current) != null;

  /// Grants what [credential] names, then asks the vault again: the grant is kept there.
  Future<void> _grant(Credential credential, {Machine? on}) async {
    final machine = on ?? widget.machines.current;
    if (!mounted || !widget.machines.all.contains(machine)) return;
    final fleet = widget.machines.watching(machine);
    if (fleet == null) return _notWatchedYet(machine);
    final tools = _toolsFor(machine);
    final vault = tools.vault;
    await showGranting(context, Granting(fleet.backend, machine, credential.name));
    if (!_stillWatching(machine, tools)) return;
    await tools.run(() => vault.lookAt(fleet.backend, machine.name));
  }

  /// Opens the current machine's vault by its passphrase, in a terminal on that machine, then asks
  /// the machine whether it is open — the terminal's exit code is not the verdict.
  Future<void> _unlockHere() async {
    await _unlockMachine(widget.machines.current);
  }

  VoidCallback? _unlockFor(Machine machine) =>
      unlockCommandFor(machine) == null ? null : () => unawaited(_unlockMachine(machine));

  Future<void> _unlockMachine(Machine machine) async {
    if (!mounted || !widget.machines.all.contains(machine)) return;
    final fleet = widget.machines.watching(machine);
    if (fleet == null) return _notWatchedYet(machine);
    final tools = _toolsFor(machine);
    await _machineActions.unlock(
      machine,
      fleet: fleet,
      tools: tools,
      stillWatching: () => _stillWatching(machine, tools),
      unlockInATerminal: (command) =>
          unlockInATerminal(context, machine: machine, command: command, open: widget.sessions.openTerminal),
    );
  }

  Future<void> _askKeepResolved() async {
    int? value = widget.settings.keepResolvedMinutes;
    final minutes = await showDialog<int>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) {
          final minutes = value;
          final valid = minutes != null && minutes >= 0;
          return AlertDialog(
            title: const Text('Keep resolved rows for'),
            content: SizedBox(
              width: Sizes.dialogNarrow,
              child: TextFormField(
                initialValue: '${widget.settings.keepResolvedMinutes}',
                keyboardType: TextInputType.number,
                onChanged: (text) => update(() => value = int.tryParse(text)),
                decoration: InputDecoration(
                  labelText: 'Minutes',
                  helperText: '0 removes rows immediately.',
                  errorText: valid ? null : 'Enter a whole number of minutes, zero or more.',
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
              FilledButton(onPressed: valid ? () => Navigator.pop(context, minutes) : null, child: const Text('Keep')),
            ],
          );
        },
      ),
    );
    if (mounted && minutes != null) await widget.settings.setKeepResolvedMinutes(minutes);
  }

  /// The forges set up on this computer.
  void _showTheForges() => widget.shell.goTo(Section.forges);

  /// Opens [entry]'s repositories as a page.
  Future<void> _openTheForge(ForgeEntry entry) async {
    widget.shell.goTo(Section.forge);
    if (_forges.current?.id != entry.id || !_forges.connected) await _forges.choose(entry);
  }

  /// The organization this computer reads, kept while the shell lives so that its last list outlives the page.
  /// The host whose page is open under *Machines*, where this computer reads an organization.
  String? _organizationHost;

  /// The exact list to return to after opening an organization machine.
  ShellPlace? _organizationHostFrom;

  /// The exact list to return to after opening an organization project.
  ShellPlace? _organizationProjectFrom;

  late final Organization? _organization = widget.organizationSource == null
      ? null
      : (Organization(widget.organizationSource!)
          // Only the real organization asks this computer's vault: a stand-in's refusals are no vault's.
          ..thisComputersVaultShut = widget.organizationSource is PoreloOrganizationSource
              ? isThisComputersVaultShut
              : null
          ..openThisComputersVault = (() => _unlockMachine(Machine.local())));

  late final HostConnections? _hostConnections =
      widget.hostConnections ?? (_organization == null ? null : widget.connectionsFor?.call(_organization));

  /// The project whose page is open under *Projects*, where this computer reads an organization.
  String? _organizationProject;

  /// The machines' rows of *My projects* beside the organization's, drawn and opened as on a list without one.
  List<({String words, Widget child})> _myMachineRows(OrganizationView view) => [
    for (final (:machine, :project) in myMachineProjects(view, widget.machines))
      (
        words: '${project.name == defaultProject ? 'Default' : project.label} ${machine.name}',
        child: projectListRow(
          machine: machine,
          project: project,
          machines: widget.machines,
          onOpen: () => _openPageProject(machine, project.name),
          commands: _pageProjectCommands(machine, project),
          muted: widget.notifications.muted.contains(project.name),
          waits: _waitWords(machine, project.name),
          local: project.name != defaultProject,
        ),
      ),
  ];

  /// A person's own projects, and one's page, read from the organization.
  Widget _organizationProjects(Organization organization) => _organizationProject == null
      ? OrganizationProjectsPage(
          organization: organization,
          connections: _hostConnections,
          onGiveToken: _giveHostToken,
          tokenBusy: _tokens.busy,
          onProject: (name) => setState(() {
            _organizationProjectFrom = const ShellPlace(Section.projects);
            _organizationProject = name;
          }),
          onHost: (project, host) {
            final machine = widget.machines.all
                .where((machine) => machine.hostCard?.name == host || machine.name == host)
                .firstOrNull;
            // A Porelo older than the carried row lists a project only after a first start there; its page says so.
            if (machine != null &&
                (widget.machines.watching(machine)?.projects.any((each) => each.name == project) ?? false)) {
              _openPageProject(machine, project);
            } else {
              setState(() {
                _organizationHostFrom = const ShellPlace(Section.projects);
                _organizationHost = host;
              });
              widget.shell.goTo(Section.machines);
            }
          },
          machineRows: _myMachineRows,
          machinesChanged: Listenable.merge(<Listenable>[
            _attention,
            widget.notifications,
            for (final machine in widget.machines.all) ?widget.machines.watching(machine),
          ]),
        )
      : OrganizationProjectPage(
          key: ValueKey((_organizationProject, _organizationPageRefresh)),
          organization: organization,
          project: _organizationProject!,
          path: _organizationDetailPath(
            _organizationProjectFrom,
            const ShellPlace(Section.projects),
            _backFromOrganizationProject,
          ),
          connections: _hostConnections,
          onGiveToken: _giveHostToken,
          onBack: _backFromOrganizationProject,
          settings: widget.settings,
          explanation: pageWords[OrganizationProjectPage.explanationId]!,
        );

  /// The organization's people, projects, hosts and owners.
  /// A person's key commands, run through the terminal.
  late final _keys = KeyCommands(receipts: SettingsReceipts(widget.settings));

  Widget _organizationPage() {
    final organization = _organization;
    return _opened() ??
        (organization == null
            ? const SizedBox.shrink()
            // Read again as a preparation starts and ends, so a machine's row says it runs.
            : ListenableBuilder(
                listenable: _hostRuns,
                builder: (context, _) => OrganizationPage(
                  key: ValueKey(widget.shell.place.key),
                  section: widget.shell.place.organizationSection,
                  path: [
                    (label: 'Organizations', go: () => _chooseTreePlace(const ShellPlace(Section.organizations), true)),
                    (
                      label: organization.view?.name ?? 'Organization',
                      go: () => _chooseTreePlace(
                        ShellPlace(Section.organization, organization: organization.view?.name ?? 'Organization'),
                        true,
                      ),
                    ),
                  ],
                  settings: widget.settings,
                  organization: organization,
                  identity: widget.identity,
                  connections: _hostConnections,
                  onGiveToken: _giveHostToken,
                  tokenBusy: _tokens.busy,
                  onPrepare: _prepareThisMachine,
                  preparing: _preparingFor,
                  onProtocol: (run) => unawaited(_openHostRun(run)),
                  prepareMachine: _commands()
                      .where((command) => command.id == 'host.prepare' && command.visible)
                      .firstOrNull,
                  takeOff: _hostRuns.hostAccess == null ? null : _takeOffCommand,
                  keys: _keys,
                  onProject: (name) {
                    setState(() {
                      _organizationProjectFrom = widget.shell.place;
                      _organizationProject = name;
                    });
                    widget.shell.goTo(Section.projects);
                  },
                  onHost: (host) {
                    final machine = widget.machines.all.where((machine) => machine.hostCard?.name == host).firstOrNull;
                    if (machine != null) return _openPageMachine(machine, from: widget.shell.place);
                    setState(() {
                      _organizationHostFrom = widget.shell.place;
                      _organizationHost = host;
                    });
                    widget.shell.goTo(Section.machines);
                  },
                ),
              ));
  }

  /// The selected machine's vault, where a forge's token is stored.
  ForgeTokenVault get _forgeTokenVault => ForgeTokenVault(
    machine: widget.machines.current,
    answers: _fleet?.reachability == Reachability.connected,
    open: widget.sessions.openTerminal,
  );

  /// What the machine shown declares it connects out with, read with its vault; another machine's never.
  List<Connection> get _heldConnections => _vault.about == widget.machines.current.name
      ? _vault.state?.connections ?? const <Connection>[]
      : const <Connection>[];

  /// Every forge set up here, as a page beside Machines and Projects. The machine's vault is read for it too, since
  /// the forges it already holds are listed from it.
  Widget _forgesPage() {
    _keepTheVaultButtonTrue(widget.machines.current, _fleet);
    return _forgesPageItself();
  }

  Widget _forgesPageItself() =>
      _opened() ??
      _explained(
        'forges',
        'My forges',
        const <({String title, String words})>[
          (
            title: 'What is in My forges?',
            words: 'Where your repositories are, each reached with a token kept in this computer\'s keychain.',
          ),
        ],
        ListenableBuilder(
          listenable: Listenable.merge(<Listenable>[?_fleet, _vault]),
          builder: (context, _) => ForgesPage(
            forges: _forges,
            held: _heldConnections,
            heldOn: widget.machines.current.name,
            organizationForge: organizationForgeAddress(_organization?.view),
            kept: _forgeRecords,
            watched: [
              for (final machine in widget.machines.all)
                if (widget.machines.watching(machine) != null) machine.name,
            ],
            usedBy: _usedBy,
            onMachine: (name) {
              final machine = widget.machines.all.where((machine) => machine.name == name).firstOrNull;
              if (machine != null) _openPageMachine(machine);
            },
            onOpen: (entry) => unawaited(_openTheForge(entry)),
            keyCheck: widget.forgeKeyCheck,
            tokenVault: _forgeTokenVault,
          ),
        ),
      );

  /// One forge's repositories, as a page.
  Widget _forgePage() {
    final machineAtOpen = widget.machines.current;
    return _opened() ??
        _explainedLeaf(
          'forge',
          ListenableBuilder(
            listenable: Listenable.merge(<Listenable>[
              for (final machine in widget.machines.all) ?widget.machines.watching(machine),
              _forgeRecords,
            ]),
            builder: (context, _) => ForgePage(
              onBack: () => widget.shell.goTo(Section.forges),
              notKnown: (host) => [
                for (final MapEntry(key: (_, known), :value) in _forgeRecords.problems.entries)
                  if (known == host) value,
              ],
              onMachine: (name) {
                final machine = widget.machines.all.where((machine) => machine.name == name).firstOrNull;
                if (machine != null) _openPageMachine(machine);
              },
              forges: _forges,
              usedBy: _usedBy,
              usedOn: _machinesWorkingOn,
              inDefault: (fullName) => (_fleet?.projects ?? const <ProjectOnScreen>[])
                  .where((each) => each.name == defaultProject)
                  .any(
                    (each) =>
                        each.project.repositoryStates.any((repository) => fullNameOf(repository.upstream) == fullName),
                  ),
              onDefaultChanged: () => unawaited(_fleet?.refresh(quietly: true)),
              machine: _fleet?.reachability == Reachability.connected ? _fleet?.backend : null,
              machineName: widget.machines.current.name,
              tokenVault: _forgeTokenVault,
              onOpenProject: (entry, fullName) => unawaited(_openProjectOfRepository(entry, fullName)),
              usedOnAt: _machinesWorkingOnAt,
              onStartWork: (project) {
                widget.machines.select(machineAtOpen);
                return project == defaultProject ? _startInDefault() : _startWorkIn(project);
              },
            ),
          ),
        );
  }

  Future<void> _openProjectOfRepository(ForgeEntry entry, String fullName) async {
    final matches = <({Machine machine, ProjectOnScreen project})>[
      for (final machine in listedMachines(widget.machines))
        for (final project in projectsOnMachine(widget.machines, machine))
          if ((forgeHoldsUrl(entry, _addressOf(project.name)) && fullNameOf(_addressOf(project.name)) == fullName) ||
              project.project.repositoryStates.any(
                (repository) =>
                    forgeHoldsUrl(entry, repository.upstream) && fullNameOf(repository.upstream) == fullName,
              ))
            (machine: machine, project: project),
    ];
    if (matches.isEmpty) return;
    final chosen = matches.length == 1
        ? matches.single
        : await showDialog<({Machine machine, ProjectOnScreen project})>(
            context: context,
            builder: (context) => SimpleDialog(
              title: const Text('Open the project on which machine?'),
              children: [
                for (final row in matches)
                  SimpleDialogOption(
                    onPressed: () => Navigator.pop(context, row),
                    child: Text('${row.project.label} on ${row.machine.name}'),
                  ),
              ],
            ),
          );
    if (chosen != null && mounted) _openPageProject(chosen.machine, chosen.project.name);
  }

  List<String> _machinesWorkingOnAt(ForgeEntry entry, String fullName) => [
    for (final machine in widget.machines.all)
      if ((widget.machines.watching(machine)?.projects ?? const <ProjectOnScreen>[]).any(
        (project) =>
            (forgeHoldsUrl(entry, _addressOf(project.name)) && fullNameOf(_addressOf(project.name)) == fullName) ||
            project.project.repositoryStates.any(
              (repository) => forgeHoldsUrl(entry, repository.upstream) && fullNameOf(repository.upstream) == fullName,
            ),
      ))
        machine.name,
  ];

  /// The watched machines on which the repository called [fullName] is worked on, or holds the
  /// settings of a project: by name, nothing else (walk 10).
  List<String> _machinesWorkingOn(String fullName) => <String>[
    for (final machine in widget.machines.all)
      if ((widget.machines.watching(machine)?.projects ?? const <ProjectOnScreen>[]).any(
        (each) =>
            fullNameOf(_addressOf(each.name)) == fullName ||
            each.project.repositoryStates.any((repository) => fullNameOf(repository.upstream) == fullName),
      ))
        machine.name,
  ];

  /// The repositories of the watched machines' projects on [entry]'s forge: what keys
  /// were given there, which removing the entry would leave without a way to take them off.
  List<String> _usedBy(ForgeEntry entry) => <String>{
    for (final machine in widget.machines.all)
      for (final project in widget.machines.watching(machine)?.projects ?? const <ProjectOnScreen>[])
        for (final url in <String>[
          _addressOf(project.name),
          for (final each in project.project.repositoryStates) each.upstream,
        ])
          if (hostOf(url) == entry.address) ?fullNameOf(url),
  }.toList()..sort();

  /// Builds a project's environment without starting anything, at a depth somebody chooses.
  Future<void> _prepareTheProject() async {
    final fleet = _fleet;
    if (fleet == null) return _notWatchedYet();
    final project = fleet.selectedProject;
    if (project == null || !project.canBeActedOn) return;
    final depth = await askHowMuchToBuild(context, project: project.name);
    if (depth == null || !mounted) return;

    final operation = widget.operations.run(
      title: 'Build the environment for ${project.name}',
      machine: widget.machines.current.name,
      output: fleet.backend.buildEnvironment(project.project.name, rebuild: depth.name),
    );
    widget.shell.openOperation(operation.id);
    // A built image changes `preparedState`, which the project card draws.
    await fleet.refresh();
  }

  /// Shows what this machine can authenticate against, and where each credential belongs.
  Future<void> _showTheProviders({Machine? on}) async {
    final machine = on ?? widget.machines.current;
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
    widget.shell.openEgress();
    await widget.egress.lookAt(fleet.backend, project, repository: repository);
  }

  /// Gives a piece of work something to read by, or takes it away. Nothing about its identity
  /// moves.
  Future<void> _nameTheWork(Task task) async {
    final fleet = _fleet;
    if (fleet == null) return _notWatchedYet();
    final caption = await askWhatItReadsAs(context, task: task);
    if (caption == null || !mounted) return;
    final answer = await fleet.backend.labelTask(task.name, label: caption);
    if (!mounted) return;
    fleet.say(answer.words);
    await fleet.refresh();
  }

  /// Opens the emergency stop for the machine being acted on, having first asked what it would
  /// stop. Agreeing is a second, separate act.
  Future<void> _stopEverything({Machine? on}) async {
    final machine = on ?? widget.machines.current;
    if (!mounted || !widget.machines.all.contains(machine)) return;
    final backend = widget.machines.watching(machine)?.backend;
    if (backend == null) return _notWatchedYet(machine);
    widget.stopping.letItBe();
    unawaited(widget.stopping.consider(backend));
    await openEmergencyStop(
      context,
      stopping: widget.stopping,
      onStopEverything: () => widget.stopping.stopEverything(backend),
    );
    widget.stopping.letItBe();
  }

  /// The same stop, on every machine at once.
  Future<void> _stopEverywhere() => openEmergencyStopEverywhere(
    context,
    machines: <String, FleetBackend>{
      for (final machine in widget.machines.all)
        if (widget.machines.watching(machine) case final fleet?) machine.name: fleet.backend,
    },
  );

  /// Shows what the vault holds, asked every time it is opened.
  Future<void> _showTheVault({Machine? on}) async {
    _goToMachineSection(MachineSection.vault, on: on);
  }

  /// Which machine, and in which state, the vault's button was last asked about.
  final _vaultAskedFor = <Machine, Reachability>{};

  /// Asks the machine in the title about its store whenever it becomes the one shown or answers
  /// again, so the button beside the stop is never a guess.
  void _keepTheVaultButtonTrue(Machine machine, FleetModel? fleet) {
    // Asked again once the machine is watched: until then it is not answering.
    if (fleet == null) {
      _vaultAskedFor.remove(machine);
      return;
    }
    if (_vaultAskedFor[machine] == fleet.reachability) return;
    _vaultAskedFor[machine] = fleet.reachability;
    if (fleet.reachability != Reachability.connected) return;
    final tools = _toolsFor(machine);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_stillWatching(machine, tools) && identical(widget.machines.watching(machine), fleet)) {
        unawaited(tools.run(() => tools.vault.lookAt(fleet.backend, machine.name)));
      }
    });
  }

  /// Enrolls this device, opens the store with it, or shuts it: the button's act, or a menu's.
  Future<void> _actOnTheVault(VaultAct act, {Machine? on}) async {
    final machine = on ?? widget.machines.current;
    if (!mounted || !widget.machines.all.contains(machine)) return;
    final tools = _toolsFor(machine);
    final vault = tools.vault;
    final backend = widget.machines.watching(machine)?.backend;
    if (backend == null) return _notWatchedYet(machine);
    final storage = vault.devices.store.storage;
    String devicesSaid() => !_stillWatching(machine, tools)
        ? '${machine.name} is no longer watched.'
        : vault.devices.problem ?? vault.devices.said ?? '';
    Future<void> runIfWatching(Future<void> Function() action) async {
      if (!_stillWatching(machine, tools)) return;
      await tools.run(action);
    }

    await showDialog<void>(
      context: context,
      builder: (context) => switch (act) {
        VaultAct.enroll => EnrollDialog(
          storage: storage,
          suggested: _hostName(),
          onEnroll: (name) => runIfWatching(() => vault.devices.enroll(backend, name)),
          answer: devicesSaid,
        ),
        VaultAct.open => OpenDialog(
          onOpen: (minutes) => runIfWatching(() async {
            await vault.devices.unlock(backend, minutes: minutes);
            if (_stillWatching(machine, tools)) await vault.look(backend);
          }),
          answer: devicesSaid,
        ),
        VaultAct.shut => ShutDialog(
          onShut: () => runIfWatching(() => vault.lock(backend)),
          answer: () => !_stillWatching(machine, tools)
              ? '${machine.name} is no longer watched.'
              : vault.problem ?? vault.shut?.words ?? '',
        ),
      },
    );
  }

  static String _hostName() {
    try {
      return Platform.localHostname;
    } on Object {
      return '';
    }
  }

  /// Shows what agents this machine has, asked every time it is opened.
  Future<void> _showAgents({Machine? on}) async {
    _goToMachineSection(MachineSection.agents, on: on);
  }

  /// Stops watching the machine being acted on, and goes back to what needs a person.
  /// What forgetting a machine does, said before it is done.
  Future<void> _forget({Machine? on}) {
    final machine = on ?? widget.machines.current;
    return _machineActions.forget(
      machine,
      warns: MachineActions.warnsOnForgetting(machine, _organization?.view, widget.settings),
      asks: _ForgetDialogs(this),
    );
  }

  /// Says what this is, what every machine it watches runs and which planner answers the planning.
  void _showAbout() {
    final planner = switch (widget.planning?.client) {
      final NamesItsBuild planner => planner.build(),
      _ => Future<PlannerBuild?>.value(),
    };
    showAboutDialog(
      context: context,
      applicationName: productName,
      applicationVersion: _version,
      applicationLegalese:
          'The interface to Porelo: agent work in guarded containers, on '
          'machines you watch from here.',
      children: <Widget>[
        const SizedBox(height: Space.normal),
        for (final machine in widget.machines.all)
          Text(
            '${machine.name}: ${switch (widget.machines.watching(machine)?.info) {
              final info? => '${info.product} ${info.version}',
              null => 'not connected',
            }}',
          ),
        FutureBuilder<PlannerBuild?>(
          future: planner,
          builder: (context, asked) => Text(
            key: const Key('about-planner'),
            asked.connectionState == ConnectionState.done ? plannerInAbout(asked.data) : 'planner: asking…',
          ),
        ),
        ?_blocks?.about,
      ],
    );
  }

  /// Starts work from a recurring job somebody named.
  Future<void> _startFromTemplate(Template job) async {
    final fleet = _fleet;
    if (fleet == null) return _notWatchedYet();
    final selected = fleet.selectedProject?.project;
    if (selected == null) return;
    // Its machine waits for the token: it takes nothing of the project, and would refuse the start.
    if (_waitWhyNot(widget.machines.current, selected.name) case final waits?) return fleet.say(waits);
    final why = await _takeIfCarried(selected.name, on: fleet);
    if (!mounted) return;
    if (why != null) return fleet.say(why);
    final project = _listed(selected.name, on: fleet) ?? selected;
    // Open at once and read behind it: waiting for the machine first left the press unanswered.
    widget.starting.publishedHostKeys = _publishedHostKeys;
    widget.starting.runningElsewhere = _runningElsewhere(project.name);
    unawaited(widget.starting.openFrom(fleet.backend, project, job));
    unawaited(_offerWhatTheHostHas(project.name));
    await _offerToStart();
  }

  /// Starts work in the selected project.
  Future<void> _startWork({String? repository, VoidCallback? onChangeProject}) async {
    final fleet = _fleet;
    if (fleet == null) return _notWatchedYet();
    final selected = fleet.selectedProject?.project;
    if (selected == null) return;
    // In default, work starts on a repository named first: the one way, wherever it is asked for.
    if (selected.name == defaultProject) return _startInDefault();
    // Its machine waits for the token: it takes nothing of the project, and would refuse the start.
    if (_waitWhyNot(widget.machines.current, selected.name) case final waits?) return fleet.say(waits);
    final why = await _takeIfCarried(selected.name, on: fleet);
    if (why != null) return fleet.say(why);
    final project = _listed(selected.name, on: fleet);
    if (project == null || !mounted) return;
    // Open at once and read behind it: waiting for the machine first left the press unanswered.
    widget.starting.publishedHostKeys = _publishedHostKeys;
    widget.starting.runningElsewhere = _runningElsewhere(project.name);
    unawaited(widget.starting.open(fleet.backend, project, repository: repository));
    unawaited(_offerWhatTheHostHas(project.name));
    await _offerToStart(onChangeProject: onChangeProject);
  }

  /// The other machines where work of the project called [name] runs, as each last said.
  List<String> _runningElsewhere(String name) => <String>[
    for (final machine in widget.machines.all)
      if (machine != widget.machines.current &&
          (widget.machines.watching(machine)?.tasks.any((task) => task.runningWork && task.project == name) ?? false))
        machine.name,
  ];

  /// The project [name] as [on] lists it, the machine acted on unless another is named.
  Project? _listed(String name, {FleetModel? on}) {
    final fleet = on ?? _fleet;
    return fleet == null ? null : MachineActions.listed(fleet, name);
  }

  /// Takes [name] if this machine carries it and this person has not taken it yet; answers why it could not be, in
  /// words, or null. On [on], the machine acted on unless another is named.
  Future<String?> _takeIfCarried(String name, {FleetModel? on}) async {
    final fleet = on ?? _fleet;
    return fleet == null ? null : MachineActions.takeIfCarried(fleet, name);
  }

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
      WorkActions(machines: widget.machines, shell: widget.shell, starting: widget.starting);

  /// On an organization's machine, offers only the repositories of [project] it has taken, and says why not the
  /// others; where it cannot be asked, says so, and every one stays offered. One the machine's own Porelo says it
  /// does not carry is never offered.
  Future<void> _offerWhatTheHostHas(String project) async {
    final starting = widget.starting;
    // What the machine's own daemon says it does not carry is never offered, whatever the host says after: a start
    // there is refused.
    final notCarried = <String>{
      for (final each in starting.project?.repositoryStates ?? const <Repository>[])
        if (each.carriedHere == false && starting.project?.name == project) each.name,
    };
    final notCarriedWords = switch (notCarried.length) {
      0 => null,
      1 => 'The machine does not carry ${notCarried.single}, and would refuse a start there.',
      final n => 'The machine does not carry $n of the repositories, and would refuse a start there.',
    };
    void offerOnly(Set<String> names, String? words) => starting.offerOnly(
      names.difference(notCarried),
      [?words, ?notCarriedWords].isEmpty ? null : [?words, ?notCarriedWords].join(' '),
    );
    if (notCarried.isNotEmpty) offerOnly(starting.project!.workRepositories.toSet(), null);
    final host = widget.machines.current.hostCard?.name;
    final connections = _hostConnections;
    if (host == null || connections == null || project == defaultProject) return;
    // The form's own machine, which the question is about, whichever is chosen meanwhile.
    final on = starting.openedOn;
    final view = _organization?.view;
    final card = view?.hosts.where((each) => each.name == host).firstOrNull;
    // Asking logs in as root: only its Machine Admin asks, and a refused login counts against anyone else.
    final mayAsk = view != null && card != null && view.holdsRoles && card.admins.contains(view.me);
    if (!connections.connected(host) || !mayAsk) {
      starting.notOfferedWords = '$host was not asked which repositories it has taken, so every one is offered.';
      return offerOnly(starting.project?.workRepositories.toSet() ?? const <String>{}, starting.notOfferedWords);
    }
    final HostProgress progress;
    // Still the same start on the same machine, after the wait: another opened meanwhile is not this one.
    bool same() => mounted && starting.project?.name == project && on != null && identical(starting.openedOn, on);
    try {
      // What it said already, wherever it was asked, is taken rather than asked again as root.
      progress = connections.heard(host) ?? await connections.ask(host);
    } on OrganizationRefused catch (refused) {
      if (!same()) return;
      return offerOnly(
        starting.project!.workRepositories.toSet(),
        '$host could not be asked which repositories it has taken, so every one is offered: ${refused.words}',
      );
    }
    final rows = progress.of(project)?.repositories ?? const [];
    if (!same() || rows.isEmpty) return;
    final work = starting.project!.workRepositories.toSet();
    final byState = <String, int>{};
    for (final row in rows) {
      if (row.state != 'taken' && work.contains(row.repository)) byState[row.state] = (byState[row.state] ?? 0) + 1;
    }
    String count(int n) => n == 1 ? '1 repository' : '$n repositories';
    offerOnly(
      {
        for (final row in rows)
          if (row.state == 'taken') row.repository,
      },
      byState.isEmpty
          ? null
          : [
              for (final MapEntry(key: state, value: n) in byState.entries)
                switch (state) {
                  'no-central' =>
                    '${count(n)} ${n == 1 ? 'names' : 'name'} no central address, so $host has not taken '
                        '${n == 1 ? 'it' : 'them'}.',
                  'waiting' => '${count(n)} ${n == 1 ? 'is' : 'are'} still to be taken by $host.',
                  _ => '${count(n)}: $state on $host.',
                },
            ].join(' '),
    );
  }

  /// Continues a finished unattended run, with what it was asked to do last time in the box.
  Future<void> _continueTheWork([Task? work]) async {
    final fleet = _fleet;
    if (fleet == null) return _notWatchedYet();
    final task = work ?? fleet.selectedTask;
    final project = (task == null ? null : _projectOf(task))?.project ?? fleet.selectedProject?.project;
    if (task == null || project == null) return;
    unawaited(widget.starting.continueFrom(fleet.backend, project, task));
    await _offerToStart();
  }

  /// The machine the start form was opened on, found by the backend it asks: never the one chosen since. Null where
  /// it is no longer watched.
  Machine? get _startMachine {
    final on = widget.starting.openedOn;
    if (on == null) return null;
    // The one acted on first: it is the one a form opened just now was opened on.
    final current = widget.machines.current;
    if (identical(widget.machines.watching(current)?.backend, on)) return current;
    return widget.machines.all.where((each) => identical(widget.machines.watching(each)?.backend, on)).firstOrNull;
  }

  Future<void> _offerToStart({VoidCallback? onChangeProject}) async {
    // Every step around the start takes the machine the form was opened on, whichever is chosen meanwhile.
    // A form whose machine is gone starts nothing, rather than on the machine chosen meanwhile.
    final machine = widget.starting.openedOn == null ? widget.machines.current : _startMachine;
    if (machine == null) {
      widget.starting.close();
      return;
    }
    final vault = _toolsFor(machine).vault;
    final signIn = _signInOn(widget.starting.signIn, machine);
    await openStartWork(
      context,
      starting: widget.starting,
      onChangeProject: onChangeProject,
      onStart: () => _beginTheRun(machine),
      onKeep: _keepAsTemplate,
      onStoreTheCredential: onTheMachineAsWritten(machine, 'porelo') == null
          ? null
          : () => _storeTheCredentialToStart(machine),
      onImportTheSignIn: onTheMachineAsWritten(machine, 'porelo') == null
          ? null
          : () => _importTheSignInToStart(machine),
      onLogIn: onTheMachineAsWritten(machine, 'porelo') == null ? null : (agent) => _logInWithTheAgent(agent, machine),
      onOpenWithThisDevice: vault.devices.enrolledHere ? () => _openWithThisDeviceToStart(machine) : null,
      onGrant: (entry) => _grantToStart(entry, machine),
      onFixInATerminal: onTheMachine(machine, _aShell, terminal: true) == null
          ? null
          : () => _fixTheUpstreamToStart(machine),
      onStoreTheMissing: reachesTheHostItself(machine) ? (missing) => _storeTheMissingToStart(machine, missing) : null,
      machine: machine.name,
    );
    // Left however it was left: only the wait is dropped, and the sign-in goes on on the machine, which is said.
    final left = signIn.leave();
    signIn.attachHere = null;
    if (left != null && widget.machines.all.contains(machine)) _say(left, on: machine);
    widget.starting.close();
  }

  /// Puts [signIn] on [machine]: its name for the sentences, whether the person reaches it from another one, and
  /// a terminal attached to its login **on that machine**, never here for a machine reached from elsewhere.
  SigningIn _signInOn(SigningIn signIn, Machine machine) => signIn
    ..machine = machine.name
    ..remote = machine.needsATunnel || (!machine.isThisComputer && machine.relay?.kind != 'wsl')
    ..cannotAttach = onTheMachine(machine, const <String>['porelo'], terminal: true) == null
        ? '${machine.name} is reached through a socket this window does not raise, so no terminal opens there '
              'from here; sign in at the machine with porelo vault login'
        : null
    ..attachHere = (attach) => _attachToTheSignIn(attach, machine, signIn);

  /// Runs [attach], as the machine named it, on [machine] in a terminal, while [signIn] says its login runs there:
  /// the person follows the link and pastes the code there, never into this program. **Closing it leaves the
  /// terminal only**; what waits on the sign-in goes on waiting.
  Future<void> _attachToTheSignIn(List<String> attach, Machine machine, SigningIn signIn) async {
    if (!mounted || !widget.machines.all.contains(machine) || !signIn.running) return;
    final command = onTheMachine(machine, attach, terminal: true);
    if (command == null) return;
    await runInATerminal(
      context,
      title: 'Sign in to ${signIn.who} on ${machine.name}',
      explanation:
          'Follow the link the terminal shows, sign in in your browser, and paste the code it gives you here, in the '
          'terminal. It goes straight to the machine and never through this program.',
      machine: machine,
      command: command,
      open: widget.sessions.openTerminal,
      stillWorking:
          'The sign-in runs on ${machine.name}. The first one builds its image, which takes a few minutes and may '
          'print nothing for a while.',
      cancel: 'Close the terminal',
    );
  }

  /// Leaves the waits on sign-ins of a machine no longer watched: their connections close, and the sign-ins go on
  /// on the machine.
  void _leaveTheSignInsOfForgottenMachines() {
    _signInsNeeded.keepOnly((name) => widget.machines.all.any((each) => each.name == name));
    bool forgotten(SigningIn signIn) {
      final on = signIn.on;
      return on != null && !widget.machines.all.any((each) => identical(widget.machines.watching(each)?.backend, on));
    }

    for (final signIn in <SigningIn>[
      widget.starting.signIn,
      _startingAgents.signing,
      ..._signInsAfterAFailedStart.values,
    ]) {
      // Whatever is still out is left too, a start or a question among them: its late answer opens nothing.
      if (forgotten(signIn) && (signIn.out || signIn.running)) signIn.leave();
    }
  }

  /// A login shell on the machine, for a person to run what the machine named.
  static const List<String> _aShell = <String>['bash', '-l'];

  /// Whether the start form is still open on [machine] after a wait: the window there, the machine still watched,
  /// and the form neither closed nor opened on another machine since.
  bool _formStillOn(Machine machine) =>
      mounted &&
      widget.machines.all.contains(machine) &&
      widget.starting.project != null &&
      identical(widget.starting.openedOn, widget.machines.watching(machine)?.backend);

  /// Opens a shell on the machine whose upstream refused its key, where the person runs the command
  /// the machine named, then asks the machine again whether work can start: the fix is its to see.
  Future<void> _fixTheUpstreamToStart(Machine machine) async {
    final command = onTheMachine(machine, _aShell, terminal: true);
    if (command == null) return;
    await runInATerminal(
      context,
      title: 'Fix the repository’s access on ${machine.name}',
      explanation:
          'Run the command the start named. Whatever it asks for goes straight to the machine and '
          'never through this program. Close the terminal when it is done.',
      machine: machine,
      command: command,
      open: widget.sessions.openTerminal,
    );
    if (!_formStillOn(machine)) return;
    await widget.starting.askAgain();
  }

  /// Grants what starting said needs a grant, in a browser, then asks the machine again whether work
  /// can start: the grant is the machine's to confirm.
  Future<void> _grantToStart(String entry, Machine machine) async {
    if (!widget.machines.all.contains(machine)) return;
    final fleet = widget.machines.watching(machine);
    if (fleet == null) return _notWatchedYet(machine);
    await showGranting(context, Granting(fleet.backend, machine, entry));
    if (!_formStillOn(machine)) return;
    await widget.starting.askAgain();
  }

  /// Opens the locked vault starting was refused on, with this device and for as long as the person
  /// chooses — then asks the machine again whether work can start.
  Future<void> _openWithThisDeviceToStart(Machine machine) async {
    if (!widget.machines.all.contains(machine)) return;
    await _actOnTheVault(VaultAct.open, on: machine);
    if (!_formStillOn(machine)) return;
    await widget.starting.askAgain();
  }

  /// Copies the sign-in the machine found into its vault, by the machine's own command, in a terminal there
  /// (the same sign-in terminal, since a shut vault asks there), then asks again whether work can start.
  Future<void> _importTheSignInToStart(Machine machine) async {
    final readiness = widget.starting.readiness;
    final command = readiness == null ? null : onTheMachine(machine, readiness.importCommand, terminal: true);
    if (command == null) return;
    await runInATerminal(
      context,
      title: 'Use the sign-in found on the machine',
      explanation:
          'The machine copies what the agent already holds into its vault. It stays on the machine and never '
          'goes through this program.',
      machine: machine,
      command: command,
      open: widget.sessions.openTerminal,
    );
    if (!_formStillOn(machine)) return;
    await widget.starting.askAgain();
  }

  /// Stores the credential starting said is missing, by the line the machine names for its
  /// provider, in a terminal there — then asks the machine again whether work can start.
  Future<void> _storeTheCredentialToStart(Machine machine) => _machineActions.storeTheCredentialToStart(
    machine,
    starting: widget.starting,
    formStillOn: () => _formStillOn(machine),
  );

  /// Stores what the machine's vault lacks beside the agent by the machine's own command, in a terminal there, then
  /// asks the machine again whether work can start: whether it is there now is the machine's to say.
  Future<void> _storeTheMissingToStart(Machine machine, MissingCredential missing) async {
    await _storeOnTheHost(machine, missing);
    if (!_formStillOn(machine)) return;
    await widget.starting.askAgain();
  }

  /// Runs on [machine] the command it named for [missing], in a terminal there, and **only there, over its own
  /// ssh**: never on this computer, whose vault is another. Answers whether it ended with exit code 0.
  Future<bool> _storeOnTheHost(Machine machine, MissingCredential missing) async {
    final command = storedOnTheHost(machine, missing);
    if (command == null || !mounted || !widget.machines.all.contains(machine)) return false;
    final end = await runInATerminal(
      context,
      title: 'Store ${missing.toStore} on ${machine.name}',
      explanation:
          '${machine.name} makes it with its own command and keeps it in your vault there. It never goes '
          'through this program, and nothing here keeps it.',
      machine: machine,
      command: command,
      open: widget.sessions.openTerminal,
    );
    return end.code == 0;
  }

  /// Runs [agent]'s own login on the machine, through Porelo, in a terminal there: its page is offered
  /// as a link to open here, and its reply to `localhost` is forwarded while the terminal is open.
  /// Then asks the machine again whether work can start.
  Future<void> _logInWithTheAgent(Agent agent, Machine machine) => _logIn(
    agent,
    on: machine,
    askAgain: widget.starting.askAgain,
    stillMissing: () => widget.starting.needsASignIn,
    stillOpen: () => _formStillOn(machine),
    from: 'the start form',
  );

  /// Opens the wizard that starts the agent each repository of [name] names, on the machine acted on.
  ///
  /// **On the machine it was chosen on**, taken at the press: another chosen while that one is read changes nothing.
  Future<void> _startTheAgents(String name) async {
    final machine = widget.machines.current;
    final fleet = _fleet;
    if (fleet == null) return _notWatchedYet(machine);
    await _machineActions.startTheAgents(
      machine,
      name,
      fleet: fleet,
      starting: _startingAgents,
      signInOn: (starting) => _signInOn(starting.signing, machine),
      openWizard: (starting) => openStartAgents(
        context,
        starting: starting,
        onLogIn: onTheMachineAsWritten(machine, 'porelo') == null
            ? null
            : (agent) => _logIn(
                agent,
                on: machine,
                stillOpen: () => mounted && widget.machines.all.contains(machine) && starting.project != null,
                askAgain: starting.askAgain,
                stillMissing: () => starting.signInsNeeded.any((each) => each.name == agent.name),
                from: 'the wizard',
              ),
        onStoreTheMissing: reachesTheHostItself(machine)
            ? (missing) async {
                await _storeOnTheHost(machine, missing);
                if (mounted && widget.machines.all.contains(machine) && starting.project != null) {
                  await starting.askAgain();
                }
              }
            : null,
      ),
    );
  }

  /// Runs [agent]'s own login on the machine, then asks again through [askAgain] whether work can
  /// start; [stillMissing] says whether it still has nothing to sign in with, and [from] where to try again.
  Future<void> _logIn(
    Agent agent, {
    Machine? on,
    required Future<void> Function() askAgain,
    required bool Function() stillMissing,
    required bool Function() stillOpen,
    required String from,
  }) async {
    final machine = on ?? widget.machines.current;
    // The machine's own command; spelled here only for a Porelo that declared a login before it named one.
    final command = onTheMachine(
      machine,
      agent.loginCommand.isNotEmpty ? agent.loginCommand : <String>['porelo', 'vault', 'login', agent.name],
      terminal: true,
    );
    if (command == null) return;
    await runInATerminal(
      context,
      title: 'Log in with ${agent.label.isEmpty ? agent.name : agent.label}',
      explanation: signInExplanation(agent, machine.name),
      machine: machine,
      command: command,
      open: widget.sessions.openTerminal,
      forwardsALoginReply: true,
      stillWorking:
          'Still working on ${machine.name}. The first sign-in builds '
          '${agent.label.isEmpty ? agent.name : agent.label}’s image, which takes a few minutes and may '
          'print nothing for a while. Then its own sign-in starts here.',
      cancel: 'Cancel the sign-in',
      whatCameOfIt: () async {
        // Asked only of the form or wizard still open on this machine.
        if (stillOpen()) await askAgain();
        final label = agent.label.isEmpty ? agent.name : agent.label;
        return stillMissing()
            ? 'Nothing was stored for $label on ${machine.name}. What the terminal printed says why; '
                  'sign in again from $from.'
            : 'Signed in to $label: the credential is stored on ${machine.name}. You can close this.';
      },
    );
    if (!stillOpen()) return;
    await askAgain();
  }

  /// Keeps what is on screen as a recurring job.
  void _keepAsTemplate() {
    final job = widget.starting.asTemplate;
    if (job == null) return;
    unawaited(widget.templates.keep(job));
  }

  /// Runs it, on the machine its form was opened on, and hands the stream to the session record rather than to
  /// this view.
  void _beginTheRun(Machine machine) {
    // Taken at the press: the form closes with it.
    final pressed = widget.starting.press();
    if (pressed == null) return;
    _run(machine, pressed);
  }

  void _run(Machine machine, StartPress pressed) {
    // The machine may have been forgotten since the press: nothing is sent then.
    if (!widget.machines.all.contains(machine)) return;
    final fleet = widget.machines.watching(machine);
    if (fleet == null) return _notWatchedYet(machine);
    final project = pressed.project;
    final named = pressed.named;
    // Somebody who chose to work by hand is taken into the work once it is up, not left at a log.
    final byHand = pressed.mode == Mode.shell || pressed.mode == Mode.agent;
    final runningBefore = <String>{
      for (final task in fleet.tasks)
        if (task.project == project && task.running) task.name,
    };
    final operation = widget.operations.run(title: pressed.title, machine: machine.name, output: pressed.send());
    if (pressed.mode == Mode.unattended) {
      _runs[operation.id] = UnattendedRun(
        machine: machine,
        machines: widget.machines,
        project: project,
        named: named,
        operation: operation,
        operations: widget.operations,
      );
    }
    widget.shell.openOperation(operation.id);
    if (byHand) unawaited(_workInItOnceUp(machine, operation, project, named, runningBefore));
    final agent = pressed.agent;
    if (pressed.signsIn && agent != null) unawaited(_offerASignInIfItFails(machine, pressed.on, operation, agent));
  }

  /// Once a start on [machine] has failed, asks that machine whether [agent] is signed in there, and where it is not
  /// offers the sign-in on the operation: a start refused for a sign-in gone missing meanwhile is **that start's
  /// failure, never retried**.
  Future<void> _offerASignInIfItFails(Machine machine, FleetBackend on, Operation operation, String agent) async {
    final ended = Completer<void>();
    void check() {
      if (!operation.running && !ended.isCompleted) ended.complete();
    }

    _waitsForAFailedStart[operation.id] = check;
    widget.operations.addListener(check);
    check();
    await ended.future;
    if (!mounted) return;
    widget.operations.removeListener(check);
    _waitsForAFailedStart.remove(operation.id);
    if (!operation.failed || !widget.machines.all.contains(machine)) return;
    final signIn = _signInOn(SigningIn(), machine);
    await signIn.ask(on, agent: agent);
    if (!mounted || !widget.machines.all.contains(machine) || signIn.signedIn || signIn.served != true) {
      signIn.leave();
      signIn.dispose();
      return;
    }
    // Its view closed while the machine was asked: a sign-in found running there is not waited on.
    final open = switch (widget.shell.opened) {
      OperationOpened(:final id) => id,
      _ => null,
    };
    if (open != operation.id) signIn.leave();
    setState(() => _signInsAfterAFailedStart[operation.id] = signIn);
  }

  /// Opens the session on the work a start brought up on [machine], once the start has finished well: the one of
  /// the name it was given, or else the one of that project that was not running before.
  Future<void> _workInItOnceUp(
    Machine machine,
    Operation operation,
    String project,
    String named,
    Set<String> runningBefore,
  ) async {
    final ended = Completer<void>();
    void check() {
      if (!operation.running && !ended.isCompleted) ended.complete();
    }

    widget.operations.addListener(check);
    check();
    await ended.future;
    widget.operations.removeListener(check);
    if (!mounted || operation.failed || !widget.machines.all.contains(machine)) return;
    final fleet = widget.machines.watching(machine);
    if (fleet == null) return _notWatchedYet(machine);
    await fleet.refresh(quietly: true);
    if (!mounted || !widget.machines.all.contains(machine)) return;
    final up = fleet.tasks.where((task) => task.project == project && task.running).toList();
    final task =
        (named.isEmpty ? null : up.where((each) => each.task == named).firstOrNull) ??
        up.where((each) => !runningBefore.contains(each.name)).firstOrNull;
    if (task == null) return;
    // The start's own terminal may have ended with it, and a look would then say none is open: the
    // person came to meet the agent, so a new one opens, as *Open a new terminal* does.
    if (Sessions.whyNot(task, machine) == null) {
      // On the new task's tab before the session open now is left, so leaving it opens nothing again where it was.
      _workView.showNewTerminal(machine.name, task);
      await widget.sessions.leave();
      if (!mounted || !widget.machines.all.contains(machine)) return;
    }
    _openSession(task, on: machine);
  }

  /// Changes what running work does with a blocked connection. **It opens nothing.**
  Future<void> _enforceOnTheWork() async {
    final fleet = _fleet;
    if (fleet == null) return _notWatchedYet();
    final task = fleet.selectedTask;
    if (task == null) return;
    final chosen = await askHowToEnforce(context, task: task.name, now: task.clearance);
    if (chosen == null || !mounted) return;
    final said = await fleet.backend.setClearance(task.name, chosen.name);
    // Refreshed first, then said: a refresh announces itself.
    await fleet.refresh();
    fleet.say(whatEnforcementDid(said, task.name));
  }

  /// The room of [task]'s own project on this machine.
  void _roomOfTheWork(Task task) {
    final fleet = _fleet;
    if (fleet == null) return _notWatchedYet();
    final project = fleet.projects.where((each) => each.name == task.project).firstOrNull;
    if (project != null) unawaited(_showTheMessages(of: project));
  }

  /// Shows whom the work may talk to, on its own machine, where each peer is moderated and a
  /// person can write to one.
  void _talkForTheWork(Task task) {
    final fleet = _fleet;
    if (fleet == null) return _notWatchedYet();
    unawaited(
      showPeers(
        context,
        backend: fleet.backend,
        task: task,
        mailboxes: fleet.mailboxes,
        sameProject: <String>{
          for (final each in fleet.tasks)
            if (each.project == task.project) each.name,
        },
      ),
    );
  }

  /// Hands a file chosen on this computer to running work, in parts, and says what came of it.
  Future<void> _handInTo(Task task) async {
    final fleet = _fleet;
    if (fleet == null) return _notWatchedYet();
    final path = await widget.pickAFile(title: 'A file to hand to ${task.shown}');
    if (path == null || !mounted) return;
    final backend = fleet.backend;
    await _handing.give(backend, task, path);
    if (!mounted) return;
    fleet.say(_handing.said ?? '');
    unawaited(_handIns.look(backend, task.name));
  }

  /// Brings [task]'s repository at the gate up to its source, and says what moved and whether its
  /// agent was told.
  Future<void> _refreshFromItsSource(Task task) async {
    final fleet = _fleet;
    if (fleet == null) return _notWatchedYet();
    String said;
    try {
      said = (await fleet.backend.refreshTask(task.name)).wordsFor(task.name);
    } on VarlinkException catch (refusal) {
      said = '${task.shown} was not brought up to its source: ${refusal.simpleName}.';
    } on VarlinkDisconnected catch (lost) {
      said = 'Lost contact with the machine: ${lost.message}';
    } on FeatureNotSupported catch (older) {
      said = '$older';
    }
    if (mounted) fleet.say(said);
  }

  /// Certifies a task for another week, by the command line, which asks this computer's agent.
  Future<void> _certifyAgain(Task task) =>
      _workActions.certifyAgain(task, notWatchedYet: _notWatchedYet, stillThere: () => mounted);

  /// Takes back a file the work was handed, chosen from what it holds.
  Future<void> _takeBackFrom(Task task) async {
    final fleet = _fleet;
    if (fleet == null) return _notWatchedYet();
    final files = task.files ?? const <HandedFile>[];
    final name = await showDialog<String>(
      context: context,
      builder: (asked) => SimpleDialog(
        title: Text('Take a file back from ${task.shown}'),
        children: <Widget>[
          for (final file in files)
            SimpleDialogOption(
              key: Key('take back ${file.name}'),
              onPressed: () => Navigator.of(asked).pop(file.name),
              child: Text('${file.name}, ${HandingIn.inWords(file.bytes)}, by ${file.from}'),
            ),
        ],
      ),
    );
    if (name == null || !mounted) return;
    final backend = fleet.backend;
    await _handing.takeBack(backend, task, name);
    if (!mounted) return;
    fleet.say(_handing.said ?? '');
    unawaited(_handIns.look(backend, task.name));
  }

  /// A person's own words straight into the work's inbox, where its agent reads them.
  Future<void> _tellTheWork(Task task) async {
    final fleet = _fleet;
    if (fleet == null) return _notWatchedYet();
    final words = await askForWords(
      context,
      title: 'Write to the agent of ${task.shown}',
      explain:
          'It goes straight into its inbox, where its agent reads it, marked as written by a person. '
          'It never leaves this machine, so it is neither signed nor filtered.',
      label: 'What you want it to know',
      confirm: 'Put it in its inbox',
      required: true,
    );
    if (words == null || words.isEmpty || !mounted) return;
    try {
      await fleet.backend.tell(task.name, words);
      fleet.say('Written into the inbox of ${task.shown}. Its agent reads it there.');
    } on VarlinkException catch (refusal) {
      fleet.say(tellRefusalWords(task.shown, refusal));
    } on VarlinkDisconnected catch (ex) {
      fleet.say('Lost contact before it was written: ${ex.message}');
    }
  }

  /// Takes a name back from work that is already running, previewed every time.
  Future<void> _narrowTheWork() async {
    final fleet = _fleet;
    if (fleet == null) return _notWatchedYet();
    final task = fleet.selectedTask;
    if (task == null) return;
    widget.narrowing.open(task);
    await openNarrowing(
      context,
      narrowing: widget.narrowing,
      onConsider: () => widget.narrowing.consider(fleet.backend),
      onApply: () => widget.narrowing.apply(fleet.backend),
    );
    final said = widget.narrowing.words;
    if (said.isNotEmpty) fleet.say(said);
    widget.narrowing.close();
  }

  /// Lets the selected work reach something it could not reach before.
  Future<void> _widenTheWork() async {
    final fleet = _fleet;
    if (fleet == null) return _notWatchedYet();
    final task = fleet.selectedTask;
    if (task == null) return;
    widget.widening.open(task);
    await openWidening(
      context,
      widening: widget.widening,
      onConsider: () => widget.widening.consider(fleet.backend),
      onApply: () => widget.widening.apply(fleet.backend),
    );
    widget.widening.close();
  }

  /// Opens one waiting push, and reads what it contains.
  Future<void> _look(PendingPush push, {Machine? on}) async {
    final fleet = widget.machines.watching(on ?? widget.machines.current);
    if (fleet == null) return _notWatchedYet(on ?? widget.machines.current);
    widget.shell.openReview();
    await widget.gate.look(fleet.backend, push);
  }

  /// Forwards the push being judged, onto a branch somebody names.
  Future<void> _approve({Machine? on}) async {
    final owner = on ?? widget.machines.current;
    final fleet = widget.machines.watching(owner);
    if (fleet == null) return _notWatchedYet(owner);
    final said = await _pushApproval.approve(
      owner,
      fleet: fleet,
      stillOn: () => mounted && (_machinePlaceOwner ?? widget.machines.current) == owner,
      branchesFor: _branchesFor,
      askWhichBranch: (push, offered, first) => askWhichBranch(
        context,
        subject: push.subject,
        toOrigin: widget.gate.project?.name == defaultProject,
        branches: offered?.branches ?? const <String>[],
        defaultBranch: offered?.defaultBranch,
        upstream: _upstreamFor(push) ?? '',
        initialBranch: first.branch,
        branchSource: first.source,
        partlyRead: widget.gate.diffReadWords,
      ),
      say: _say,
    );
    if (said == null || !mounted) return;
    _afterAForward(said, on: owner);
  }

  /// The forward of the push judged at the gate, asking this window.
  PushApproval get _pushApproval =>
      PushApproval(gate: widget.gate, settings: widget.settings, machines: widget.machines);

  /// Says what came of a forward and goes back to the gate, unless it was refused: a refused key's way
  /// through stays in the review.
  void _afterAForward(String said, {Machine? on}) {
    final machine = on ?? widget.machines.current;
    if (!mounted || !widget.machines.all.contains(machine)) return;
    if (said.isNotEmpty) _say(said, on: machine);
    // Repositories that could not be read are said in the gate's list, not a reason to stay on a review gone.
    if (widget.gate.otherProblem == null && widget.gate.keyRefused == null) widget.shell.openGate();
    // What waits is read again at once: the project's badge said "1" after the push was through
    // (walk 8).
    unawaited(widget.machines.watching(machine)?.refresh(quietly: true));
  }

  /// Keeps [key] for the refused forward's address, then forwards again onto the same branch.
  Future<void> _keepKey(SshKey key, {Machine? on}) async {
    final owner = on ?? widget.machines.current;
    final fleet = widget.machines.watching(owner);
    if (fleet == null) return _notWatchedYet(owner);
    final said = await _pushApproval.keepKey(owner, fleet: fleet, key: key, say: _say);
    if (!mounted) return;
    _afterAForward(said, on: owner);
  }

  /// Opens a terminal on the machine with what the refusal names to run, shown first and started only
  /// when the person says so; then reads the keys again.
  Future<void> _refusedKeyInATerminal({Machine? on}) async {
    final refused = widget.gate.keyRefused?.refused;
    final machine = on ?? widget.machines.current;
    final fleet = widget.machines.watching(machine);
    if (fleet == null) return _notWatchedYet(machine);
    if (refused == null || refused.command.isEmpty) return;
    final command = onTheMachine(machine, refused.command, terminal: true);
    if (command == null) {
      fleet.say('${machine.name} is not a machine a terminal is opened on from here.');
      return;
    }
    final start = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('A terminal on ${machine.name}'),
        content: SizedBox(
          width: Sizes.dialog,
          child: DialogScroll(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text('This runs on the machine, in a terminal here, once you start it:'),
                const SizedBox(height: Space.small),
                SelectableText(
                  refused.command.join(' '),
                  key: const Key('refused-key-command'),
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                ),
              ],
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Not now')),
          FilledButton(
            key: const Key('refused-key-start'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Start it'),
          ),
        ],
      ),
    );
    if (start != true || !mounted) return;
    await runInATerminal(
      context,
      title: 'On ${machine.name}',
      explanation: 'It runs on the machine. Nothing it shows goes through this program.',
      machine: machine,
      command: command,
      open: widget.sessions.openTerminal,
    );
    if (!mounted || !widget.machines.all.contains(machine)) return;
    await widget.gate.readKeys(fleet.backend);
  }

  /// Whether [machine] is still the one this window shows the gate of, after an await.
  bool _stillShows(Machine machine) =>
      mounted && widget.machines.all.contains(machine) && (_machinePlaceOwner ?? widget.machines.current) == machine;

  /// Starts a trial of the push looked at, on [on], its own machine: asked first, pinned to the commit the review
  /// read, in a terminal so its start is seen; then its shell, with the person's command typed and not run.
  Future<void> _tryThePush({Machine? on}) async {
    final owner = on ?? widget.machines.current;
    final fleet = widget.machines.watching(owner);
    if (fleet == null) return _notWatchedYet(owner);
    final gate = widget.gate;
    final push = gate.looking;
    final commit = gate.reviewed;
    final project = gate.project?.name;
    if (push == null || project == null || commit == null || !isFullCommit(commit)) return;
    // One at a time per push: a second start would take the first one's place unseen.
    if (gate.trialOf(owner.name, project, push.id) != null) return;
    final command = await askToTryThePush(
      context,
      push: push,
      commit: commit,
      machine: owner.name,
      command: widget.settings.trialCommand(owner.name, project),
    );
    if (command == null || !_stillShows(owner)) return;
    try {
      await widget.settings.setTrialCommand(owner.name, project, command);
    } on ArgumentError {
      fleet.say('The command could not be kept, so no trial was made.');
      return;
    }
    if (!_stillShows(owner)) return;
    final repository = push.repository.isEmpty ? null : push.repository;
    final start = onTheMachine(owner, trialStart(project, push, commit, repository: repository), terminal: true);
    if (start == null || !mounted) {
      fleet.say('${owner.name} is not a machine a terminal is opened on from here.');
      return;
    }
    int? code;
    var said = '';
    await runInATerminal(
      context,
      title: 'A trial of ${push.subject} on ${owner.name}',
      explanation:
          'Its container is made from the project\'s image and holds the commit you reviewed. '
          'Nothing it does reaches the gate.',
      machine: owner,
      command: start,
      open: widget.sessions.openTerminal,
      onExit: (exit) => code = exit,
      shown: (text) => said = text,
      key: const Key('trial-start-terminal'),
    );
    // What the start made is kept even where the window shows another machine or push now: it stands until removed.
    if (!mounted || !widget.machines.all.contains(owner)) return;
    PushTrial trial({required String task, required String holds, bool usable = true}) => PushTrial(
      machine: owner.name,
      project: project,
      push: push.id,
      pushName: push.name,
      repository: repository,
      task: task,
      commit: holds,
      usable: usable,
    );
    switch (readTrialStart(code: code, said: said, reviewed: commit)) {
      case TrialMoved():
        fleet.say('${push.subject} moved since you reviewed it, so no trial was made. Its review is read again.');
        // Only the review of that very push is read again: another may be looked at by now.
        if (_stillShows(owner) && gate.looking?.id == push.id) await gate.movedSinceItsReview(fleet.backend);
      case TrialFailed(:final words):
        fleet.say(words);
        // A start that failed after making its container leaves a task only stopping ends.
        final left = await _trialTaskOn(fleet, project, push.name, repository, commit);
        if (left == null || !mounted) return;
        final standing = trial(task: left.task.isEmpty ? left.name : left.task, holds: commit, usable: false);
        gate.keepTrial(standing);
        await _refuseTheTrial(
          owner,
          'A trial task ${standing.task} stands on this push, though its start did not answer as asked. $words',
          standing,
        );
      case TrialRefused(:final words, :final task, commit: final holds):
        final standing = task == null || holds == null ? null : trial(task: task, holds: holds, usable: false);
        if (standing != null) gate.keepTrial(standing);
        await _refuseTheTrial(owner, words, standing);
      case TrialStarted(:final task):
        final standing = trial(task: task, holds: commit);
        gate.keepTrial(standing);
        if (_stillShows(owner) && gate.looking?.id == push.id) await _openTheTrial(on: owner);
    }
  }

  /// The trial's task on [fleet]'s machine: the no-agent task of [project] on the push [push] at [commit], named
  /// [task] where given, from the list, read again once where it does not show one; null where none is.
  Future<Task?> _trialTaskOn(
    FleetModel fleet,
    String project,
    String push,
    String? repository,
    String commit, {
    String? task,
  }) async {
    Task? find() =>
        trialTaskIn(fleet.tasks, project: project, push: push, repository: repository, commit: commit, task: task);
    if (find() case final found?) return found;
    await fleet.refresh(quietly: true);
    return find();
  }

  /// Opens the shell of the trial standing for the push looked at on [on], with the kept command typed into it on its
  /// first attach and not run; once it is put away, the push's review is read again, so what is beside it is what
  /// waits now.
  Future<void> _openTheTrial({Machine? on}) async {
    final owner = on ?? widget.machines.current;
    final fleet = widget.machines.watching(owner);
    if (fleet == null) return _notWatchedYet(owner);
    final gate = widget.gate;
    final project = gate.project?.name;
    final push = gate.looking;
    if (project == null || push == null) return;
    final trial = gate.trialOf(owner.name, project, push.id);
    if (trial == null) return;
    if (!trial.usable || trial.commit != gate.reviewed) {
      fleet.say('The trial ${trial.task} does not hold the commit reviewed here now, so its shell is not opened.');
      return;
    }
    final listed = await _trialTaskOn(fleet, project, trial.pushName, trial.repository, trial.commit, task: trial.task);
    if (!_stillShows(owner)) return;
    if (listed == null) {
      fleet.say(
        'The trial ${trial.task} is not listed on this machine as a trial of this push, so its shell is not opened.',
      );
      return;
    }
    final attach = onTheMachine(owner, trialAttach(trial.task), terminal: true);
    if (attach == null) {
      fleet.say('${owner.name} is not a machine a terminal is opened on from here.');
      return;
    }
    final command = widget.settings.trialCommand(owner.name, project) ?? const <String>[];
    // Typed on the first attach alone: a reopened shell may be in the middle of something.
    final typed = trial.typed || command.isEmpty ? null : trialLine(command);
    trial.typed = true;
    if (!mounted) return;
    await runInATerminal(
      context,
      title: 'The trial ${trial.task} on ${owner.name}',
      explanation: typed == null
          ? 'Its shell, in the trial container. Run its build or tests there.'
          : 'Its shell, in the trial container. Your command is typed and not run: press Enter to run it.',
      machine: owner,
      command: attach,
      open: widget.sessions.openTerminal,
      typedIn: typed,
      key: const Key('trial-shell-terminal'),
    );
    if (!_stillShows(owner)) return;
    if (gate.looking case final now? when now.id == trial.push) await gate.look(fleet.backend, now);
  }

  /// Says why the trial that stands is not used, offering only to stop and remove it, where its task is known.
  Future<void> _refuseTheTrial(Machine owner, String words, PushTrial? trial) async {
    if (!mounted) return;
    final end = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('The trial is not used'),
        content: SizedBox(
          width: Sizes.dialog,
          child: Text(words, key: const Key('trial-refused')),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Not now')),
          if (trial != null)
            FilledButton(
              key: const Key('trial-refused-end'),
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Stop and remove it'),
            ),
        ],
      ),
    );
    if (end != true || trial == null || !mounted) return;
    await _endTheTask(owner, trial);
  }

  /// Stops and removes the trial standing for the push looked at on [on].
  Future<void> _endTheTrial({Machine? on}) async {
    final owner = on ?? widget.machines.current;
    final project = widget.gate.project?.name;
    final push = widget.gate.looking;
    if (project == null || push == null) return;
    final trial = widget.gate.trialOf(owner.name, project, push.id);
    if (trial == null) return;
    await _endTheTask(owner, trial);
  }

  /// Stops [trial]'s task on its machine and removes it, through the machine's own calls, each said apart: only the
  /// no-agent task of its project on its push and commit, as the list shows it, never one by its name alone. Carried
  /// through where the window has moved on, since what is half done is said either way.
  Future<void> _endTheTask(Machine owner, PushTrial trial) async {
    final fleet = widget.machines.watching(owner);
    if (fleet == null) return _notWatchedYet(owner);
    final listed = await _trialTaskOn(
      fleet,
      trial.project,
      trial.pushName,
      trial.repository,
      trial.commit,
      task: trial.task,
    );
    if (listed == null) {
      fleet.say(
        'The trial ${trial.task} is not listed on this machine as a trial of this push, so nothing was stopped.',
      );
      return;
    }
    try {
      await fleet.backend.stopTask(listed.name);
      fleet.say('The trial ${trial.task} was stopped.');
    } on Object catch (fault) {
      fleet.say('The trial ${trial.task} was not stopped: ${_trialFault(fault)}');
      return;
    }
    try {
      final removed = await fleet.backend.removeTask(listed.name);
      if (removed.removed) {
        widget.gate.forgetTrial(trial);
        fleet.say('The trial ${trial.task} was removed.');
      } else {
        fleet.say('The trial ${trial.task} was stopped, and not removed: ${removed.outcome}.');
      }
    } on Object catch (fault) {
      fleet.say('The trial ${trial.task} was stopped, and not removed: ${_trialFault(fault)}');
    }
  }

  /// What went wrong with a call about a trial, in words.
  static String _trialFault(Object fault) => switch (fault) {
    VarlinkException(:final parameters, :final simpleName) => switch (parameters['message']) {
      final String message when message.isNotEmpty => '$message.',
      _ => '$simpleName.',
    },
    VarlinkDisconnected(:final message) => 'lost contact with the machine: $message',
    _ => '$fault',
  };

  /// The host key fingerprints the first forge kept here publishes for itself; none where none
  /// answers.
  Future<List<String>> _publishedHostKeys() async {
    for (final entry in _forges.entries) {
      try {
        final reached = await _forges.reach(entry);
        if (reached != null) return await reached.forge.hostKeyFingerprints();
      } on Object {
        continue;
      }
    }
    return const <String>[];
  }

  /// Fetches [push] into a clone of this computer the person chooses, in a terminal of the window's own so a host key
  /// or a passphrase can be answered: only once the folder is a clone of the push's repository, and never through a
  /// shell. What came of it, read from the clone; null where nothing was asked.
  Future<String?> _fetchHere(PendingPush push, {required Machine on, String? login}) async {
    final PushFetch fetch;
    final List<String> ssh;
    try {
      fetch = PushFetch.parse(push.fetchFrom(login));
      // Apart from the copied line: only the options the window itself reaches the machine with, or none at all.
      ssh = FetchHere.sshOptionsFor(on, windows: desk.isWindows, environment: desk.environment);
    } on FetchRefused catch (refused) {
      return refused.words;
    }
    // Read before the first wait: the gate may be of another project by the time the folder is chosen.
    final project = widget.gate.project;
    final repository = '${project?.name ?? ''}:${push.repository}';
    final cloneOf = _cloneOf(project, push);
    final folder = await widget.pickAFolder(
      initialDirectory: _fetchingHere.folderOf(repository),
      title: 'Fetch into this clone',
    );
    if (folder == null || !mounted) return null;
    final why = await _fetchingHere.whyNot(folder, <String>[?cloneOf, fetch.url]);
    if (!mounted) return null;
    if (why != null) return why;
    final List<String> command;
    try {
      command = _fetchingHere.command(folder, fetch, ssh: ssh);
    } on FetchRefused catch (refused) {
      return refused.words;
    }
    var last = '';
    final end = await runInATerminal(
      context,
      title: 'Fetch into $folder',
      explanation:
          'git fetches the push from ${on.name} into $folder. If ssh asks for a host key or a passphrase, answer it '
          'here. Nothing is checked out or built.',
      machine: on,
      command: command,
      open: widget.sessions.openTerminal,
      stillWorking: 'git is fetching. It may print nothing for a while.',
      cancel: 'Stop the fetch',
      lastLine: (line) => last = line,
      // Closed by itself only once git did its work; a failure stays open for git's words to be read.
      finish: (code) async => code == 0,
    );
    if (!mounted || !end.started) return null;
    return _fetchingHere.after(
      folder,
      fetch,
      repository: repository,
      commit: push.commit,
      code: end.code,
      lastLine: last,
    );
  }

  /// The address of the repository [push] waits in, as [project] names it, which a clone it is fetched into must name;
  /// null where the machine names none.
  String? _cloneOf(Project? project, PendingPush push) {
    final states = project?.repositoryStates ?? const <Repository>[];
    final upstream = states
        .where((each) => push.repository.isEmpty ? each.own : each.name == push.repository)
        .firstOrNull
        ?.upstream;
    return upstream == null || upstream.isEmpty ? null : upstream;
  }

  /// The upstream the machine names for the repository holding the push.
  String? _upstreamFor(PendingPush push) =>
      widget.gate.project?.repositoryStates.where((each) => each.name == push.repository).firstOrNull?.upstream;

  /// The branches and default reported by a reachable forge, or null when none answers.
  Future<({List<String> branches, String defaultBranch})?> _branchesFor(PendingPush push) async {
    final upstream = _upstreamFor(push);
    final there = upstream == null ? null : onGitHub(upstream);
    if (there == null) return null;
    for (final entry in _forges.entries) {
      try {
        final reached = await _forges.reach(entry);
        if (reached == null) continue;
        final repository = await reached.forge.repository(there);
        return (branches: await reached.forge.branches(there), defaultBranch: repository.defaultBranch);
      } on Object {
        continue;
      }
    }
    return null;
  }

  /// Drops the request being judged, with why in the person's words for the task it came from.
  Future<void> _reject({Machine? on}) async {
    final machine = on ?? widget.machines.current;
    final fleet = widget.machines.watching(machine);
    if (fleet == null) return _notWatchedYet(machine);
    await _pushApproval.reject(
      machine,
      fleet: fleet,
      askWhy: () => askForWords(
        context,
        title: 'Drop the request',
        explain:
            'The work stays in the mirror; only the request is gone. The task it came from is told '
            'in its inbox, with your words when you give them, so its agent knows why.',
        label: 'Why, for its agent (optional)',
        confirm: 'Drop it',
      ),
      stillThere: () => mounted,
      openGate: widget.shell.openGate,
    );
  }

  /// A start asked for in the dialog, recorded as one from the menu is. The dialog shows what came
  /// back; the record is what keeps a failure once the dialog is closed.
  Future<Started> _startAskedInTheDialog(Machine machine) async {
    final started = await widget.machines.startPoreloOn(machine);
    widget.operations.run(
      title: 'Start Porelo on ${machine.host}',
      machine: machine.name,
      output: _saidByAStart(machine, started),
    );
    return started;
  }

  Stream<String> _saidByAStart(Machine machine, Started started) async* {
    yield Tunnels.startCommandFor(machine).join(' ');
    yield started.words;
    if (!started.went) throw FailedSaying(started.words);
  }

  /// The second wizard: another user that runs work on a machine prepared before, watched as a
  /// machine of its own — its own daemon, tasks and vault.
  Future<void> _addAUser() => _addAMachine(only: MachineKind.newUser);

  /// Asks which user a new machine runs work as: the one Porelo's setup script creates there.
  Future<void> _askTheWorkUser() async {
    final name = await showDialog<String>(
      context: context,
      builder: (context) => _WorkUserDialog(current: widget.settings.workUser),
    );
    if (name != null) await widget.settings.setWorkUser(name);
  }

  /// Asks for another machine to watch, starts watching it, and goes there.
  Future<void> _addAMachine({MachineKind? only}) async {
    var thenConnections = false;
    final machine = await askForAMachine(
      only: only,
      context,
      // As the side bar lists them: this machine is listed though nothing was saved for it.
      taken: listedMachines(widget.machines).map((each) => each.name),
      trying: widget.machines.tryMachine,
      starting: _startAskedInTheDialog,
      hostKeys: widget.machines.hostKeys,
      setup: widget.machines.setup,
      workUser: widget.settings.workUser,
      draft: widget.settings.setupDraft,
      remember: widget.settings.setSetupDraft,
      openTerminal: widget.sessions.openTerminal,
      countKeyslots: widget.machines.keyslotsOn,
      socketAt: widget.machines.socketAt,
      whyNotLoggedIn: () => widget.machines.tunnels.lastLoginRefusal,
      thenConnections: () => thenConnections = true,
      // Every line that runs in a WSL distribution is kept in the operations record, as it ran.
      wslSteps: (onReady) => WslSteps(
        onReady: onReady,
        record: (distribution, line, said) => widget.operations.run(
          title: 'In $distribution: $line',
          machine: distribution,
          output: Stream<String>.fromIterable(<String>[line, if (said.trim().isNotEmpty) said.trimRight()]),
        ),
      ),
    );
    if (machine == null) return;
    await widget.machines.add(machine);
    // What the machine says about itself, read once it answers and is the one shown: a machine that
    // cannot run a task is said so before the first start. Adding it does not move what is being
    // acted on, so it is read when the person goes there. Added either way.
    // A machine the wizard set up was asked by its own last step, and goes on to its connections.
    if (!thenConnections) _checkWhenShown(machine);
    if (!thenConnections || !mounted) return;
    // The wizard's last step: how it connects out, now that its daemon can be asked.
    widget.machines.select(machine);
    widget.shell.openMachine(machine);
    await _showConnections();
  }

  /// Starts Porelo where it is not answering, then checks the machine once it answers.
  Future<void> _startThenCheck({Machine? on}) async {
    final machine = on ?? widget.machines.current;
    if (!await _startTheDaemon(on: machine)) return;
    await _checkOnceItAnswers(machine);
  }

  /// Waits for a section asked of [machine] while it is listed and not watched yet, and reads it once the machine is
  /// watched, if the person is still there; another such wait takes its place.
  void _readOnceWatched(Machine machine, MachineSection section) {
    final place = widget.shell.place.key;
    _stopReadingOnceWatched();
    late final VoidCallback again;
    again = () {
      final listed = widget.machines.all.where((each) => each.name == machine.name).firstOrNull;
      if (!mounted || listed == null || widget.shell.place.key != place) return _stopReadingOnceWatched();
      if (widget.machines.watching(listed) == null) return;
      _stopReadingOnceWatched();
      unawaited(_readMachineSection(listed, section));
    };
    _readingOnceWatched = again;
    widget.machines.addListener(again);
  }

  VoidCallback? _readingOnceWatched;

  void _stopReadingOnceWatched() {
    if (_readingOnceWatched case final again?) widget.machines.removeListener(again);
    _readingOnceWatched = null;
  }

  /// Checks [machine] the first time it is the one shown and answers, once: of the fleet watching it then, which a
  /// reconnect replaces.
  void _checkWhenShown(Machine machine) {
    var done = false;
    late final VoidCallback stop;
    stop = widget.machines.follow(machine, (fleet) {
      if (done || !mounted) return;
      if (widget.machines.current != machine || fleet?.reachability != Reachability.connected) return;
      done = true;
      // Called from within the first call too, where [stop] is not set yet.
      scheduleMicrotask(() => stop());
      // After the frame that shows the machine: going there closes what was open for the one before.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.machines.current == machine) unawaited(_checkFirstTime(machine));
      });
    });
  }

  /// Asks [machine] what it can run, and takes the page only where it has something to say: a person
  /// who came to it for a row of work goes on to that row. It stays one action away otherwise.
  Future<void> _checkFirstTime(Machine machine) async {
    if (!mounted || !widget.machines.all.contains(machine)) return;
    final tools = _toolsFor(machine);
    final readiness = tools.readiness;
    final fleet = widget.machines.watching(machine);
    if (fleet == null) return _notWatchedYet(machine);
    await tools.run(() => readiness.look(fleet.backend));
    if (_stillWatching(machine, tools) && widget.machines.current == machine && readiness.ready != true) {
      _goToMachineSection(MachineSection.health);
    }
  }

  /// Checks [machine] once it answers, if it is still the one shown. Waits half a minute at most.
  Future<void> _checkOnceItAnswers(Machine machine) async {
    // The start is an operation that connects again when it is done; the check waits for that,
    // and is not run against a daemon that did not come. Of the fleet watching it then, which a reconnect replaces.
    final answering = Completer<void>();
    final stop = widget.machines.follow(machine, (fleet) {
      if (fleet?.reachability == Reachability.connected && !answering.isCompleted) answering.complete();
    });
    try {
      await answering.future.timeout(machineWait(const Duration(seconds: 30), machine: machine.name));
    } on TimeoutException {
      return;
    } finally {
      stop();
    }
    if (mounted && widget.machines.all.contains(machine)) await _checkTheMachine(on: machine);
  }

  /// Offers to start a daemon on a machine that is not answering, and starts it on a yes; answers
  /// whether it was asked to.
  ///
  /// The one thing a silent machine can still be asked. What runs is named before it runs: this
  /// is the interface reaching further into somebody else's machine than forwarding a socket goes,
  /// and it goes no further than a line somebody read and agreed to.
  Future<bool> _startTheDaemon({Machine? on}) async {
    final machine = on ?? widget.machines.current;
    if (!mounted || !widget.machines.all.contains(machine)) return false;
    if (!machine.canBeStartedHere) return false;
    final where = machine.isThisComputer ? 'this computer' : machine.host;
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Start Porelo on $where?'),
        content: SizedBox(
          width: Sizes.dialogMedium,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                machine.isThisComputer
                    ? 'It is not answering. This starts the daemon here, as you. Nothing else is touched.'
                    : 'It is not answering. This logs in and starts the daemon there, as the user you '
                          'log in as. Nothing else on that machine is touched.',
              ),
              const SizedBox(height: Space.normal),
              SelectableText(
                Tunnels.startCommandFor(machine).join(' '),
                key: const Key('what-would-run'),
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              ),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
          FilledButton(
            key: const Key('start-it'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Start it'),
          ),
        ],
      ),
    );
    if (yes != true) return false;
    widget.operations.run(title: 'Start Porelo on $where', machine: machine.name, output: _startingSaid(machine));
    return true;
  }

  /// What the start prints, as an operation: the line, then what came back, then the verdict.
  ///
  /// Erroring the stream is how a failure reaches the session record, and connecting again is the
  /// only thing that can say whether it worked — a line that ran cleanly proves nothing.
  Stream<String> _startingSaid(Machine machine) async* {
    yield Tunnels.startCommandFor(machine).join(' ');
    final started = await widget.machines.startPoreloOn(machine);
    yield started.words;
    if (!started.went) throw FailedSaying(started.words);
    await widget.machines.raiseAgainIfNeeded(machine, asked: true);
    final fleet = widget.machines.watching(machine);
    if (fleet == null) {
      throw FailedSaying('${machine.name} is being opened again, so whether it answers is not known yet.');
    }
    await fleet.connect();
    final answering = fleet.reachability == Reachability.connected;
    yield answering ? 'It answers now.' : 'It still does not answer.';
    if (!answering) throw const FailedSaying('It was started, and still nothing answers.');
  }

  /// Offers to stop the daemon on a machine that answers, says first what that costs, and stops it
  /// on a yes.
  ///
  /// **The cost as this machine gives it**: its tasks run on without their daemon, and what goes is
  /// the watching — every open view of it — and any clearance question raised while nothing is
  /// there to ask it, which runs out unanswered. What runs is named before it runs, as a start's is.
  Future<void> _stopTheDaemon({Machine? on}) async {
    final machine = on ?? widget.machines.current;
    if (!mounted || !widget.machines.all.contains(machine)) return;
    if (!machine.needsATunnel) return;
    final fleet = widget.machines.watching(machine);
    if (fleet == null) return _notWatchedYet(machine);
    final running = fleet.tasks.where((task) => task.running).length;
    final waiting = fleet.clearance.count;
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Stop Porelo on ${machine.host}?'),
        content: SizedBox(
          width: Sizes.dialogMedium,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'What runs there goes on running ($running running now), but nothing here '
                'watches it until Porelo is started again. A clearance question raised meanwhile '
                'goes unanswered and runs out.',
                key: const Key('stopping-costs'),
              ),
              if (waiting > 0) ...<Widget>[
                const SizedBox(height: Space.small),
                Text(
                  waiting == 1
                      ? 'One question is waiting for an answer now, and would go unanswered.'
                      : '$waiting questions are waiting for an answer now, and would go unanswered.',
                  key: const Key('stopping-leaves-questions'),
                ),
              ],
              const SizedBox(height: Space.normal),
              SelectableText(
                Tunnels.stopCommandFor(machine).join(' '),
                key: const Key('what-would-run'),
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              ),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
          FilledButton(
            key: const Key('stop-it'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Stop it'),
          ),
        ],
      ),
    );
    if (yes != true) return;
    widget.operations.run(
      title: 'Stop Porelo on ${machine.host}',
      machine: machine.name,
      output: _stoppingSaid(machine),
    );
  }

  /// What the stop prints, as an operation: the line, what came back, then the verdict — which is
  /// the machine no longer answering, not the line's exit code.
  Stream<String> _stoppingSaid(Machine machine) async* {
    yield Tunnels.stopCommandFor(machine).join(' ');
    final stopped = await widget.machines.stopPoreloOn(machine);
    yield stopped.words;
    if (!stopped.went) throw FailedSaying(stopped.words);
    final fleet = widget.machines.watching(machine);
    if (fleet == null) {
      throw FailedSaying('${machine.name} is being opened again, so whether it still answers is not known yet.');
    }
    await fleet.connect();
    final answering = fleet.reachability == Reachability.connected;
    yield answering ? 'It still answers.' : 'It no longer answers. Start it again from its menu.';
    if (answering) throw const FailedSaying('It was stopped, and something still answers.');
  }

  /// Shows what a tile's agent writes on the whole right side, following, as its agent formats it.
  /// Closing it makes it small again: it stays on its tile all along.
  void _enlargeConsole(Tile tile) {
    final task = tile.task;
    if (task == null) return;
    _actOn(tile);
    widget.logs.open(tile.fleet.backend, task.name, taskLog, formatted: true);
    widget.shell.openLog(task.name, taskLog, formatted: true);
  }

  /// Asks which log, then opens it. Reading starts whether or not it stays on screen.
  Future<void> _askWhichLog(Task task) async {
    final fleet = _fleet;
    if (fleet == null) return _notWatchedYet();
    final log = await askWhichLog(context, task: task.name, logs: fleet.backend.logsOf(task.name));
    if (log == null) return;
    widget.logs.open(fleet.backend, task.name, log);
    widget.shell.openLog(task.name, log);
  }

  /// Asks before removing, then removes. The refusal, if there is one, arrives on its own.
  Future<void> _askToRemove(Task task) async {
    final fleet = _fleet;
    if (fleet == null) return _notWatchedYet();
    final agreed = await confirmRemove(context, task: task.shown, running: task.running);
    if (!agreed) return;
    await fleet.removeEvenIfRunning(task.name);
  }

  /// Takes a piece of work down and starts it again from scratch. **Nothing is started after a
  /// refused removal** — that would lose the reason.
  Future<void> _recreate(Task task) async {
    // The machine the task is on, whichever is chosen while it is confirmed or cleared.
    final machine = widget.machines.current;
    final fleet = _fleet;
    if (fleet == null) return _notWatchedYet(machine);
    final agreed = await confirmRecreate(context, task: task.shown, helpers: task.helpers);
    if (!agreed || !mounted || !widget.machines.all.contains(machine)) return;
    final clear = await fleet.clearTheWayToRecreate(task.name);
    if (!clear || !mounted || !widget.machines.all.contains(machine)) return;

    final project = fleet.projects
        .where((each) => each.name == task.project)
        .map((each) => each.project.name)
        .firstOrNull;
    final operation = widget.operations.run(
      title: 'Recreate ${task.shown}',
      machine: machine.name,
      // The same name and the same agent, mode, prompt and model: recreating changes the environment.
      output: fleet.backend.startTask(
        task: task.task,
        project: project,
        agent: task.agent.isEmpty ? null : task.agent,
        mode: task.mode.recognized ? task.mode : null,
        prompt: task.prompt.isEmpty ? null : task.prompt,
        model: task.model?.isEmpty ?? true ? null : task.model,
        repository: fleet.projectOf(task)?.repositoryOf(task),
      ),
    );
    widget.shell.openOperation(operation.id);
  }

  /// Finds a command and opens its home.
  Future<void> _openFinder() async {
    final machine = _machinePlaceOwner ?? widget.machines.current;
    final chosen = await showCommandFinder(context, _commands());
    if (chosen == null || !mounted) return;
    // Something with no single place on screen runs at once; everything else is shown where it
    // lives, so the next time it is found there.
    if (chosen.home == Home.none || chosen.home == Home.appBar || chosen.home == Home.openedView) {
      chosen.run();
    } else {
      if ({Home.machineTitle, Home.machineMenu, Home.statusLine}.contains(chosen.home)) {
        _revealFoundAt(ShellPlace(Section.machine, machine: machine), chosen.id);
        return;
      }
      if (chosen.home == Home.organizationRow && _organization?.view != null) {
        _revealFoundAt(
          ShellPlace(Section.organization, organization: _organization!.view!.name),
          chosen.id,
          unfold: true,
        );
        return;
      }
      if (chosen.home == Home.machineRow) {
        final run = _hostRuns.preparing
            .where((run) => chosen.group == run.name || chosen.group == '${run.project} server')
            .firstOrNull;
        if (run != null) {
          _revealFoundAt(
            ShellPlace(
              Section.machine,
              machine: Machine(name: run.name, socketPath: ''),
            ),
            chosen.id,
          );
          return;
        }
        _revealFoundAt(ShellPlace(Section.machine, machine: machine), chosen.id);
        return;
      }
      if (chosen.home == Home.organizationRow) {
        _revealFoundAt(const ShellPlace(Section.organizations), chosen.id);
        return;
      }
      // Where it lives: a piece of work's tile is under Work, a project's menu on its page, setting
      // one up on Projects, and the rest on the machine's page.
      widget.shell.show(
        chosen.id,
        section: switch (chosen.home) {
          Home.tileMenu => Section.work,
          Home.projectMenu || Home.repositoryRow || Home.startTile || Home.templateTile => Section.project,
          Home.attentionRow => Section.attention,
          Home.machineRow => Section.machines,
          Home.forgeRow => Section.forges,
          Home.organizationRow => Section.organization,
          Home.projectRow => Section.projects,
          _ => Section.machine,
        },
      );
    }
  }

  void _revealFoundAt(ShellPlace place, String command, {bool unfold = false}) {
    void resume() => _revealFoundAt(place, command, unfold: unfold);
    if (!_beforeNavigation(place.section, resume, block: place.block)) return;
    widget.shell.choosePlace(place);
    if (unfold && !widget.shell.foldedOpen.contains(place.key)) widget.shell.toggleFold(place.key);
    widget.shell.showOnItem(command);
  }

  void _openPlanningTask(PlanningBoard board, String name) {
    if (!_beforeNavigation(Section.work, () => _openPlanningTask(board, name))) return;
    if (board.disposed) return;
    final machine = _planningTaskMachine(board, name);
    if (machine == null) return;
    final fleet = widget.machines.watching(machine);
    if (fleet == null) return _notWatchedYet(machine);
    final task = _plannedTaskOn(fleet, board.project, name);
    if (task == null) return;
    widget.machines.select(machine);
    fleet.selectProject(board.project);
    fleet.selectTask(task.name);
    widget.shell.goTo(Section.work);
    _openWork();
  }

  String? _planningTaskUnavailable(PlanningBoard board, String name) {
    final machine = _planningTaskMachine(board, name);
    if (machine == null || board.disposed) return 'This window no longer knows the machine for $name.';
    final fleet = widget.machines.watching(machine);
    return fleet == null || _plannedTaskOn(fleet, board.project, name) == null
        ? 'This window does not know task $name on ${machine.name}.'
        : null;
  }

  /// The machine a planned task [name] of [board]'s project is looked up on: the one this window started it on, as its
  /// kept offer names, the latest first; else the machine the board's planning stands for.
  Machine? _planningTaskMachine(PlanningBoard board, String name) {
    for (final kept in widget.settings.plannedOffers.reversed) {
      if (kept.project != board.project || kept.task != name) continue;
      if (widget.machines.all.where((machine) => machine.name == kept.machine).firstOrNull case final machine?) {
        return machine;
      }
    }
    return _planningMachine(board.backend, project: board.project);
  }

  /// The task the planner names [name] in [project] on [fleet]'s machine: by its name within the project, or by its
  /// container where the planner names that.
  static Task? _plannedTaskOn(FleetModel fleet, String project, String name) =>
      fleet.tasks.where((task) => task.project == project && (task.task == name || task.name == name)).firstOrNull;

  void _openWork() {
    final fleet = _fleet;
    if (fleet == null) return _notWatchedYet();
    final task = fleet.selectedTask;
    if (task == null) return;
    widget.shell.openDetail();
    // Asked when the detail opens, for this one task: it runs git inside the container.
    unawaited(widget.held.look(fleet.backend, task.name));
    unawaited(_handIns.look(fleet.backend, task.name));
  }

  /// Reports what the project file opens, creating nothing.
  ///
  /// Without [repository] this is the plan every repository of the project gets; with one, that
  /// plan and what the repository adds to it.
  void _checkWorkCanStart({String? repository}) {
    final fleet = _fleet;
    if (fleet == null) return _notWatchedYet();
    final project = fleet.selectedProject?.project;
    if (project == null) return;
    final operation = widget.operations.run(
      title: repository == null
          ? 'Show what ${project.name} would open'
          : 'Show what ${project.name} · $repository would open',
      machine: widget.machines.current.name,
      output: fleet.backend.startTask(project: project.name, dryRun: true, repository: repository),
    );
    widget.shell.openOperation(operation.id);
  }

  @override
  Widget build(BuildContext context) {
    final commands = _commands().where((command) => command.visible).toList();
    final shortcuts = <ShortcutActivator, Intent>{
      for (final command in commands)
        if (command.shortcut != null) command.shortcut!: _RunCommand(command.id),
    };
    final size = WindowSize.fromContext(context);

    return Shortcuts(
      shortcuts: shortcuts,
      child: Actions(
        actions: <Type, Action<Intent>>{
          _RunCommand: CallbackAction<_RunCommand>(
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
              if (open) widget.shell.revealPlace();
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
                  if (widget.newerVersion.arrived) NewerVersionBanner(onRestart: () => SystemNavigator.pop()),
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
                          child: switch (widget.shell.section) {
                            Section.work => _workArea(),
                            Section.attention => _needsYou(),
                            // The screen draws Planning's head and a detail page's breadcrumb, with the i beside it
                            // and the first-time words under it.
                            Section.planning => _explained(
                              'planning',
                              Section.planning.label,
                              pageWords['planning']!,
                              _planningWithItsStart(),
                              wordsInPage: true,
                            ),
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
                              widget.shell.place.organizationSection == null
                                  ? _organizationsFacts(one: true)
                                  : _organizationPage(),
                            Section.forge => _forgePage(),
                            Section.machine || Section.project => ListenableBuilder(
                              listenable: _hostRuns,
                              builder: (context, _) => widget.shell.section == Section.project
                                  ? _machineArea()
                                  : switch (widget.shell.place.machineSection) {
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

  Widget _organizationButton(WindowSize size) {
    final name = _organization?.view?.name ?? 'No organization';
    final command = organizationAddressCommands(context, _organization).first;
    return Tooltip(
      message: command.unavailable == null ? name : '$name — ${command.unavailable}',
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: size.organizationButtonWidth),
        child: TextButton(
          key: const Key('organization-choice'),
          onPressed: command.available ? command.run : null,
          child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      ),
    );
  }

  Widget _barOverflow(List<Command> commands) => PopupMenuButton<String>(
    key: const Key('bar-overflow'),
    tooltip: 'More actions',
    onSelected: (id) {
      if (id == 'finder') {
        unawaited(_openFinder());
        return;
      }
      if (id == 'machines.add') {
        _addAMachine();
        return;
      }
      if (id == 'about') {
        _showAbout();
        return;
      }
      if (id == 'walk') {
        widget.walk?.show();
        return;
      }
      if (id == 'options') {
        unawaited(
          showDialog<void>(
            context: context,
            builder: (context) => SimpleDialog(
              title: const Text('Options'),
              children: [
                _zoomRow(),
                for (final group in const ['Options', logsGroup]) ...[
                  if (group == logsGroup)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(Space.wide, Space.normal, Space.wide, Space.tight),
                      child: Text(logsGroup, style: Theme.of(context).textTheme.titleSmall),
                    ),
                  for (final command in commands)
                    if (command.home == Home.appBar && command.group == group)
                      SimpleDialogOption(
                        key: Key(command.id),
                        onPressed: command.available
                            ? () {
                                Navigator.pop(context);
                                command.run();
                              }
                            : null,
                        // As in the menu: a log by its file alone, and the choice in force marked.
                        child: Row(
                          children: [
                            Icon(command.checked ?? false ? Icons.check : null),
                            const SizedBox(width: Space.small),
                            Expanded(
                              child: Text(
                                group == logsGroup &&
                                        command.id.startsWith('log.') &&
                                        !command.id.startsWith('log.level')
                                    ? _logFileWords(command)
                                    : command.label,
                              ),
                            ),
                          ],
                        ),
                      ),
                ],
              ],
            ),
          ),
        );
        return;
      }
      final command = commands.where((command) => command.id == id && command.available).firstOrNull;
      command?.run();
    },
    itemBuilder: (_) => [
      const PopupMenuItem(value: 'finder', child: Text('Find a command (Ctrl+K)')),
      const PopupMenuItem(value: 'machines.add', child: Text('Watch another machine…')),
      for (final command in commands)
        if (command.home == Home.appBar && command.group == 'Machines' && command.id != 'machines.add')
          PopupMenuItem(
            value: command.id,
            enabled: command.available,
            child: Text(command.unavailable == null ? command.label : '${command.label} — ${command.unavailable}'),
          ),
      const PopupMenuItem(value: 'options', child: Text('Options')),
      if (widget.walk?.hidden ?? false) const PopupMenuItem(value: 'walk', child: Text('Show the guided walk')),
      const PopupMenuItem(value: 'about', child: Text('About Porelo')),
    ],
  );

  Widget _blockPage() =>
      _blocks?.page(widget.shell.place) ?? const Center(child: Text('This window has no such page.'));

  /// The planning screen of the planning the window was given, or one line that none is reached, or why not yet.
  Widget _planningPage() => switch ((widget.planning, _planning)) {
    (final planning?, final boards?) => ListenableBuilder(
      listenable: planning.client,
      builder: (context, _) => switch (planning.client) {
        PlanningReach(notReached: final words?) => _planningLine(
          words,
          start: switch (planning.client) {
            final StartsWhenAsked planner when planner.startOffered => planner.startNow,
            _ => null,
          },
          service: switch (planning.client) {
            final OffersThePlannerService service => service,
            _ => null,
          },
        ),
        _ => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (planning.client case final OffersThePlannerService service)
              if (service.restartOffered case final offered?) _plannerRestartOffer(service, offered),
            Expanded(child: _planningScreen(planning, boards)),
          ],
        ),
      },
    ),
    _ => _planningLine(planningNotReached),
  };

  /// The planning screen over [boards] of [planning], once its planner is reached.
  Widget _planningScreen(EmbeddedPlanning planning, PlanningBoards boards) => PlanningScreen(
    boards: boards,
    host: _planningHost,
    startTask: planning.startTask,
    taskChanges: _planningTaskChanges,
    agents: _planningAgents!,
    wizards: const WindowPlanningWizards(),
    chooseDirectory: (initial) => pickAPlanningDirectory(initialDirectory: initial),
    pageButton: PageExplanationButton(id: 'planning', settings: widget.settings),
    pageNote: _planningWords(
      started: switch (planning.client) {
        StartedItsPlanner(:final startedProgram) => startedProgram,
        _ => null,
      },
    ),
  );

  /// The offer to restart the planner's service, where the planner that answers is an older build than the package
  /// installed, as after an upgrade.
  /// Where a restart from the window left the same build answering, the banner says so in place of offering the same
  /// restart again.
  Widget _plannerRestartOffer(OffersThePlannerService service, ({String running, String installed}) offered) =>
      MaterialBanner(
        key: const Key('planning-restart-offer'),
        content: Text(
          service.restartUnchanged
              ? 'The planner service was restarted, but porelo-planner ${offered.running} still answers, not the '
                    'package installed, ${offered.installed}: the restart did not change the running version. '
                    '`journalctl --user -u porelo-planner` says which program the service ran.'
              : 'The planner that answers is porelo-planner ${offered.running}; the package installed is '
                    '${offered.installed}. Restart the planner service to run the installed one.',
        ),
        actions: [
          if (service.restartUnchanged)
            const SizedBox.shrink()
          else
            FilledButton(
              key: const Key('planning-restart-service'),
              onPressed: service.serviceBusy ? null : () => unawaited(_restartPlannerService(service)),
              child: const Text('Restart the planner'),
            ),
        ],
      );

  Future<void> _restartPlannerService(OffersThePlannerService service) async {
    final refused = await service.restartService();
    if (!mounted || refused == null) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(refused)));
  }

  /// Asks the person before the planner's service is started for good, saying what then stays running and open, and
  /// starts it on their yes; a refusal stays said in the planning place.
  Future<void> _startPlannerService(OffersThePlannerService service) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const Key('planning-service-confirm'),
        title: const Text('Start the planner service?'),
        content: SizedBox(
          width: Sizes.dialog,
          child: DialogScroll(child: Text(plannerServiceStartWords, key: const Key('planning-service-words'))),
        ),
        actions: [
          TextButton(
            key: const Key('planning-service-no'),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Not now'),
          ),
          FilledButton(
            key: const Key('planning-service-yes'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Start it and let the account linger'),
          ),
        ],
      ),
    );
    // A start under way, or one made meanwhile from outside the window, is not asked of systemctl once more.
    if (yes != true || !mounted || service.serviceBusy || service.serviceState is! PlannerServiceStopped) return;
    await service.startService();
  }

  /// Opens a terminal of the window's own on this computer, in the person's shell, with [line] typed in and not run;
  /// once it is closed, [service] looks for the planner again, which the install may have brought.
  Future<void> _openInstallTerminal(OffersThePlannerService service, String line) async {
    final shell = switch (Platform.environment['SHELL']) {
      final given? when given.startsWith('/') && FileSystemEntity.isFileSync(given) => given,
      _ => '/bin/sh',
    };
    await runInATerminal(
      context,
      key: const Key('planning-install-terminal'),
      title: 'Install porelo-planner',
      explanation:
          'The install command is typed in below and not run. Read it, then press Enter to run it; sudo asks for '
          'your password in the terminal, never here.',
      machine: Machine.local(),
      command: [shell],
      open: widget.sessions.openTerminal,
      typedIn: line,
      showCommand: false,
      stillWorking: 'The terminal stays open until you close it.',
      cancel: 'Close the terminal',
    );
    if (mounted) await service.reach();
  }

  /// Whether the planning the window was given is reached, so its count can be said.
  /// Opens the board filtered to the stories waiting for review: on the project shown when it has some, else on the
  /// first project that has some, since the count covers every project and a board shows one. Stories wait as the
  /// count takes them, in the state their workflow's last work ends in.
  void _openReview() {
    final planning = _planning;
    final shown = planning?.selected;
    // Only a live board is one the count was taken from; a stale one may still say reviews that are gone.
    bool reviewing(PlanningBoard board) {
      if (!board.live || board.unsupported) return false;
      final waiting = planningStoryReviewState(board.snapshot);
      return waiting != null && board.stories.any((story) => story.state == waiting);
    }

    final board = shown != null && reviewing(shown)
        ? shown
        : planning?.projects
              .map((project) => planning.sources.where((each) => each.project == project))
              .expand((boards) => boards.where(reviewing).take(1))
              .firstOrNull;
    widget.shell.choosePlace(
      ShellPlace(
        Section.planning,
        project: board?.project,
        planningSource: board == null ? null : planning?.sourceOf(board),
        planningFilter: PlanningFilter.review,
      ),
    );
  }

  bool get _planningReached => switch (widget.planning?.client) {
    null => false,
    PlanningReach(notReached: _?) => false,
    _ => true,
  };

  /// One line that planning is not reached, with a button that starts the planner where the person may start it.
  /// Where no screen draws Planning's head, the window's own head over [words].
  Widget _planningLine(String words, {Future<void> Function()? start, OffersThePlannerService? service}) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PageHead(title: Section.planning.label, id: 'planning', settings: widget.settings),
      _planningWords(),
      Expanded(
        child: _planningReason(words, start: start, service: service),
      ),
    ],
  );

  /// Planning's first-time words, standing under its head. The screen draws them in a different place on the board, a
  /// detail page and its fallback, so one global key carries them across, opened and seen once.
  ///
  /// Where the window [started] the planner that answers, they say so: a person expecting a planner of their own finds
  /// there that another one answers, and no lasting line stands above every page for it.
  Widget _planningWords({String? started}) => PageExplanation(
    key: _planningWordsKey,
    id: 'planning',
    settings: widget.settings,
    parts: [
      ...pageWords['planning']!,
      if (started != null)
        (title: 'Which planner answers?', words: 'No planner was serving, so the window started $started.'),
    ],
  );

  Widget _planningReason(String words, {Future<void> Function()? start, OffersThePlannerService? service}) => Center(
    child: Padding(
      padding: const EdgeInsets.all(Space.loose),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            words,
            key: const Key('planning-not-reached'),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          if (start != null) ...[
            const SizedBox(height: Space.loose),
            FilledButton(
              key: const Key('planning-start-planner'),
              onPressed: () => unawaited(start()),
              child: const Text('Start the planner'),
            ),
          ],
          if (service != null) ...[
            const SizedBox(height: Space.loose),
            if (service.serviceBusy)
              const CircularProgressIndicator(key: Key('planning-service-busy'))
            else
              Wrap(
                alignment: WrapAlignment.center,
                spacing: Space.normal,
                runSpacing: Space.normal,
                children: [
                  if (service.serviceState is PlannerServiceStopped)
                    FilledButton(
                      key: const Key('planning-start-service'),
                      onPressed: () => unawaited(_startPlannerService(service)),
                      child: const Text('Start the planner service'),
                    ),
                  if ((service.serviceState, service.installLine) case (PlannerServiceMissing(), final line?))
                    FilledButton(
                      key: const Key('planning-install-planner'),
                      onPressed: () => unawaited(_openInstallTerminal(service, line)),
                      child: const Text('Open a terminal with the install command'),
                    ),
                  // Beside every offer: the service may have been started, or the package installed, outside the
                  // window.
                  TextButton(
                    key: const Key('planning-look-again'),
                    onPressed: () => unawaited(service.reach()),
                    child: const Text('Look again'),
                  ),
                ],
              ),
          ],
        ],
      ),
    ),
  );

  Widget _cardsPage() => switch (widget.identity) {
    final identity? => IdentityPage(model: identity),
    // Only a window built without one, as in a test of another page: nothing here can read the key then.
    null => const Center(child: Text('Your key and card cannot be read in this window.')),
  };

  void _chooseTreePlace(ShellPlace place, bool branch, {bool selectMachine = true}) {
    if (!_beforeNavigation(
      place.section,
      () => _chooseTreePlace(place, branch, selectMachine: selectMachine),
      block: place.block,
    )) {
      return;
    }
    if (place.machineSection != null &&
        place.machine != null &&
        (!widget.machines.all.contains(place.machine) ||
            _hostRuns.preparing.any((run) => run.name == place.machine!.name))) {
      place = ShellPlace(Section.machine, machine: place.machine);
    }
    if (!branch) _leaveDrawer();
    setState(() {
      _organizationProject = null;
      _organizationHost = null;
      _organizationHostFrom = null;
      _organizationProjectFrom = null;
      _projectFrom = null;
    });
    final machine = place.machine;
    if (selectMachine && machine != null && widget.machines.all.contains(machine)) widget.machines.select(machine);
    widget.shell.choosePlace(place, branch: branch);
    if (place.section == Section.work) _workView.search.clear();
  }

  void _goToMachineSection(MachineSection section, {Machine? on}) {
    final machine = on ?? widget.machines.current;
    if (!mounted || !widget.machines.all.contains(machine)) return;
    final place = ShellPlace(Section.machine, machine: machine, machineSection: section);
    if (widget.shell.place.key == place.key) {
      unawaited(_readMachineSection(machine, section));
    } else {
      _chooseTreePlace(place, false, selectMachine: on == null);
    }
  }

  /// Whether [machine] is one an organization's card names, so its managing is its Machine Admins' list.
  bool _hasMachineAdmins(Machine machine) =>
      _onTheOrganizationsPage(machine) &&
      (_organization?.view?.hosts.any((host) => host.name == machine.hostCard!.name) ?? false);

  /// Whether [machine]'s page is its organization's page of it, as a machine an organization's card names is.
  bool _onTheOrganizationsPage(Machine machine) => machine.hostCard != null && _organization != null;

  /// The way back from one of [machine]'s sections: its machines, then the machine.
  List<LeafPathStep> _machineSectionPath(Machine machine) => [
    (label: 'My machines', go: () => _chooseTreePlace(const ShellPlace(Section.machines), true)),
    (label: machine.name, go: () => widget.shell.openMachine(machine)),
  ];

  Widget _machineSection(MachineSection section) {
    final machine = widget.shell.place.machine!;
    if (!widget.machines.all.contains(machine)) return _machineFacts();
    final fleet = widget.machines.watching(machine);
    final explanationId = machineSectionPageId(section);
    if (fleet == null) return _notWatchedYetPage(machine, section.label, explanationId: explanationId);
    final tools = _toolsFor(machine);
    return ListenableBuilder(
      listenable: Listenable.merge([
        fleet,
        tools.vault,
        tools.vault.devices,
        tools.connections,
        tools.inventory,
        tools.authentication,
        tools.readiness,
      ]),
      builder: (context, _) {
        final answering = fleet.reachability == Reachability.connected;
        final readAgo = howLongSince(
          _sectionReadAt[ShellPlace(Section.machine, machine: machine, machineSection: section).key],
        );
        final opened = _opened(on: machine);
        final notices = <Widget>[
          if (!answering) ...[
            Text('${machine.name} does not answer.', style: TextStyle(color: Theme.of(context).colorScheme.error)),
            Text(readAgo == null ? 'The read time of these rows is not known.' : 'Read $readAgo ago; last known rows.'),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                key: const Key('machine-section-retry'),
                onPressed: () async {
                  await fleet.refresh();
                  if (mounted && widget.machines.all.contains(machine)) {
                    setState(() => _sectionRetries[machine] = (_sectionRetries[machine] ?? 0) + 1);
                    await _readMachineSection(machine, section);
                  }
                },
                child: const Text('Try again'),
              ),
            ),
          ],
        ];
        final placeKey = ShellPlace(Section.machine, machine: machine, machineSection: section).key;
        final LeafHead head = (
          id: 'machine-section $placeKey',
          path: _machineSectionPath(machine),
          pathKey: ValueKey('machine-section-path ${machine.name}'),
          notices: notices,
          stale: !answering,
          filter: _sectionFilters.putIfAbsent(placeKey, TextEditingController.new),
        );
        // A section drawn as a leaf names itself; Tasks and Projects keep the head drawn here.
        final leaf = opened == null && section != MachineSection.tasks && section != MachineSection.projects;
        final body =
            opened ??
            switch (section) {
              MachineSection.tasks => _workArea(onlyMachine: machine),
              MachineSection.vault => _explainedLeaf(explanationId, _machineVault(machine, fleet, tools, head)),
              MachineSection.projects => ListView(
                padding: const EdgeInsets.all(Space.normal),
                children: [
                  const WaitingAction(label: 'Put a project on…'),
                  FilteredListSection(
                    key: ValueKey('machine-projects ${machine.name}'),
                    title: 'Projects',
                    storageId: 'machine-projects ${machine.name}',
                    rows: [
                      for (final row in machineProjectRows(
                        machine: machine,
                        machines: widget.machines,
                        onProject: (project) => _openPageProject(
                          machine,
                          project,
                          from: ShellPlace(Section.machine, machine: machine, machineSection: MachineSection.projects),
                        ),
                        projectCommands: (project) => _pageProjectCommands(machine, project),
                        waits: (project) => _waitWords(machine, project.name),
                      ))
                        (words: row.name, child: row.row),
                    ],
                  ),
                ],
              ),
              MachineSection.managing =>
                _hasMachineAdmins(machine)
                    ? _machineOnePage(
                        machine.hostCard!.name,
                        onlyAdmins: true,
                        path: _machineSectionPath(machine),
                        explanationId: machineAdminsPageId,
                        explanation: machineAdminsWords,
                      )
                    : _machineFacts(managing: true, head: head),
              MachineSection.console => SshConsoleView(
                // Its own state per machine: a login chosen on one machine's console is never carried to the next.
                key: ValueKey<String>('ssh-console-view ${machine.name}'),
                machine: machine,
                head: head,
                settings: widget.settings,
                commandFor: ({required asRoot}) => _sshConsoleLine(machine, asRoot: asRoot),
                openTerminal: widget.sessions.openTerminal,
                // In the words the page and the console's own refusal use, and nothing is started.
                unavailable: sshConsoleRefusal(machine) ?? (answering ? null : '${machine.name} does not answer.'),
                rootOffered: rootConsoleOffered(machine, _organization?.view),
                rootUnavailable:
                    sshConsoleRefusal(machine, asRoot: true) ?? (answering ? null : '${machine.name} does not answer.'),
              ),
              _ => _explainedLeaf(explanationId, _machineToolPage(machine, fleet, section, tools, head)),
            };
        // An answering machine's Tasks list draws this head itself, with its count and filter.
        final ownHead =
            !leaf && (section != MachineSection.tasks || opened != null || fleet.refusal != null || !answering);
        // The head drawn here is the page's where nothing is opened over it and nothing below draws one: Projects,
        // or Tasks while a refusal takes its list's place.
        final explained =
            opened == null &&
            (section == MachineSection.projects || section == MachineSection.tasks && fleet.refusal != null);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (ownHead)
              Padding(
                padding: const EdgeInsets.all(Space.normal),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PageHead(
                      title: section.label,
                      path: _machineSectionPath(machine),
                      pathKey: ValueKey('machine-section-path ${machine.name}'),
                      id: explained ? explanationId : null,
                      settings: explained ? widget.settings : null,
                    ),
                    if (explained)
                      PageExplanation(id: explanationId, settings: widget.settings, parts: pageWords[explanationId]!),
                    ...notices,
                  ],
                ),
              ),
            Expanded(
              child: opened != null || answering || leaf
                  ? body
                  : ExcludeFocus(
                      child: IgnorePointer(
                        child: Opacity(opacity: Opacities.stale, child: body),
                      ),
                    ),
            ),
            if (opened != null || section != MachineSection.tasks && section != MachineSection.managing)
              StatusLine(
                fleet: fleet,
                operations: widget.operations,
                machine: machine.name,
                cannotNotify: widget.notifications.problem,
                highlighted: widget.shell.highlight == 'operations.show',
                onShowOperations: widget.shell.openOperations,
              ),
          ],
        );
      },
    );
  }

  /// The SSH Console's line on [machine], as root where [asRoot]: root is asked of the organization again at the press,
  /// so a role taken meanwhile opens nothing.
  List<String> _sshConsoleLine(Machine machine, {required bool asRoot}) {
    if (asRoot && !rootConsoleOffered(machine, _organization?.view)) {
      throw StateError("Only a person listed as ${machine.name}'s admin logs in there as root.");
    }
    return sshConsoleCommand(machine, asRoot: asRoot);
  }

  /// A page of [machine] while it is listed and not watched yet, as while it reconnects: nothing of it is read, and the
  /// page says so under its [title], with its way back and its status line. It is drawn anew once the machine is
  /// watched.
  Widget _notWatchedYetPage(Machine machine, String title, {String? explanationId}) => Column(
    key: ValueKey('not-watched-yet-page ${machine.name}'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.all(Space.normal),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PageHead(
              title: title,
              path: _machineSectionPath(machine),
              pathKey: ValueKey('machine-section-path ${machine.name}'),
              id: explanationId,
              settings: explanationId == null ? null : widget.settings,
            ),
            if (explanationId != null)
              PageExplanation(id: explanationId, settings: widget.settings, parts: pageWords[explanationId]!),
            Text('${machine.name} is not answering yet: it is being opened. This page is read once it answers.'),
          ],
        ),
      ),
      const Spacer(),
      StatusLine(
        fleet: null,
        operations: widget.operations,
        machine: machine.name,
        cannotNotify: widget.notifications.problem,
        onShowOperations: widget.shell.openOperations,
      ),
    ],
  );

  /// [machine]'s vault, as [fleet], which watches it, reads it.
  Widget _machineVault(Machine machine, FleetModel fleet, MachineTools tools, LeafHead head) {
    final backend = fleet.backend;
    final state = tools.vault.state;
    final commands = [
      // The vault's own menu holds only the vault's actions, so they stand in it rather than in a submenu of it.
      for (final command in _machineMenu(on: machine))
        if (command.id.startsWith('vault.') && command.id != 'vault.show') command.inSubmenu(null),
    ];
    final primaryId = state?.exists == false
        ? 'vault.make'
        : state?.readable == false
        ? 'vault.passphrase'
        : null;
    final primary = commands.where((command) => command.id == primaryId).firstOrNull;
    return VaultView(
      key: const Key('vault-view'),
      vault: tools.vault,
      head: head,
      atTheMachine: sitsAtTheMachine(machine),
      actions: [
        if (primary != null)
          Tooltip(
            message: primary.unavailable ?? primary.label,
            child: FilledButton(
              key: Key(primary.id),
              onPressed: primary.available ? primary.run : null,
              child: Text(primary.label),
            ),
          ),
        const WaitingAction(label: 'Store an entry…'),
        CommandMenu(
          key: const Key('vault-actions'),
          commands: commands,
          tooltip: 'What can be done with this vault',
          highlight: widget.shell.highlight,
          onShown: widget.shell.shown,
        ),
      ],
      notes: [
        if (primary?.unavailable case final reason?) Text(reason),
        const Text('No value is shown, copied or logged.'),
        // Only this computer's vault keeps hosts' identities; a host given back already is given up from here.
        if (machine.isThisComputer)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.small),
            child: ListenableBuilder(
              listenable: _hostRuns,
              builder: (context, _) => KeptHostIdentities(
                hosts: _hostRuns.identitiesHere,
                problem: _hostRuns.identitiesHereProblem,
                whyNot: _hostRuns.whyNotGiveUp,
                onGiveUp: (host) => unawaited(_giveUpHost(host)),
              ),
            ),
          ),
      ],
      onRevoke: (slot) => unawaited(tools.run(() => tools.vault.devices.revoke(backend, slot))),
      onUnlockHere: unlockCommandFor(machine) != null ? () => unawaited(_unlockMachine(machine)) : null,
      onMakeHere: makeCommandFor(machine) != null ? () => unawaited(_makeTheVault(on: machine)) : null,
      onGrant: (credential) => unawaited(_grant(credential, on: machine)),
    );
  }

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
  Future<void> _carryCredential(Machine machine, MachineTools tools, Provider provider) async {
    final watched = widget.machines.watching(machine)?.backend;
    if (watched == null || watched is! CarriesCredentials) return _notWatchedYet(machine);
    final FleetBackend host = watched;
    final receiver = watched as CarriesCredentials;
    // This computer's own daemon, asked afresh over its own socket: a watched entry found by name could be a host
    // of that name, and one still connecting has nothing open to ask.
    final here = widget.thisComputer();
    var opened = false;
    Future<CarryingBackend> ready() async {
      if (!opened) {
        await here.open();
        opened = true;
      }
      return here;
    }

    await showCarryCredential(
      context,
      provider: provider,
      hostName: machine.name,
      sources: () async {
        final on = await ready();
        final vault = await on.credentials();
        final agents = await on.agentsOn();
        List<ImportableCredential>? importable;
        try {
          importable = await on.importableCredentials();
        } on Object {
          // An older Porelo, or one whose listing failed: the agents' own findings stand in, and the vault's entries
          // still show.
          importable = null;
        }
        return sourcesFor(provider, vault: vault, agents: agents.agents, importable: importable);
      },
      carry: (source, {required replace}) async {
        return carry(here: await ready(), host: receiver, source: source, provider: provider.name, replace: replace);
      },
    );
    if (!mounted || !_stillWatching(machine, tools)) return;
    // What the host holds now decides which providers it reads as authenticated.
    await tools.run(() => tools.authentication.look(host));
  }

  Future<void> _importProvider(Machine machine, MachineTools tools, String? agent) async {
    if (!_stillWatching(machine, tools)) return;
    final backend = widget.machines.watching(machine)?.backend;
    if (backend == null) return _notWatchedYet(machine);
    await tools.run(() => tools.authentication.importFor(backend, agent: agent));
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          widget.shell.place.machine == machine &&
          widget.shell.place.machineSection == MachineSection.agents) {
        _revealProviders(machine);
      }
    });
  }

  /// One of [machine]'s tool pages, as [fleet], which watches it, reads it.
  Widget _machineToolPage(
    Machine machine,
    FleetModel fleet,
    MachineSection section,
    MachineTools tools,
    LeafHead head,
  ) {
    final backend = fleet.backend;
    switch (section) {
      case MachineSection.credentials:
        final storesHere = onTheMachine(machine, const ['porelo'], terminal: false) != null;
        return ConnectionsView(
          head: head,
          connections: tools.connections,
          onAdd: () => unawaited(_addAConnection(on: machine)),
          onForget: (match) => unawaited(tools.run(() => tools.connections.forget(backend, match))),
          onStoreInATerminal: storesHere ? () => unawaited(_storeInATerminal(on: machine)) : null,
          onSendAKey: storesHere
              ? ({String? file, String? pasted}) => _sendAKey(file: file, pasted: pasted, on: machine)
              : null,
          keysAt: widget.machines.setup.sshDirectory,
          pick: widget.pickAFile,
          destinations: KeyedSubtree(
            key: _destinationCards.putIfAbsent(machine, GlobalKey.new),
            child: DestinationsDialog(
              key: ObjectKey(backend),
              backend: backend,
              embedded: true,
              filter: head.filter,
              answering: fleet.reachability == Reachability.connected,
              readAgain: _sectionRetries[machine] ?? 0,
            ),
          ),
        );
      case MachineSection.agents:
        return AgentsView(
          head: head,
          inventory: tools.inventory,
          subtitle:
              '${AgentsView.countWords(tools.inventory)} · ${AuthenticationView.countWords(tools.authentication)}',
          providers: Command(
            id: 'machine.providers',
            label: 'Providers on this machine',
            group: 'Machine',
            run: () => _revealProviders(machine),
          ),
          providerRows: KeyedSubtree(
            key: _providerCards.putIfAbsent(machine, GlobalKey.new),
            child: AuthenticationView(
              authentication: tools.authentication,
              filter: head.filter,
              reads: machine.isThisComputer
                  ? ImportReads.thisComputer
                  : machine.kind == 'wsl'
                  ? ImportReads.wsl
                  : ImportReads.host,
              onImport: (agent) => unawaited(_importProvider(machine, tools, agent)),
              onCarry: machine.isThisComputer || machine.kind == 'wsl' || backend is! CarriesCredentials
                  ? null
                  : (provider) => unawaited(_carryCredential(machine, tools, provider)),
            ),
          ),
        );
      case MachineSection.health:
        return HostReadinessView(
          head: head,
          readiness: tools.readiness,
          machine: machine.name,
          onCheckAgain: () => unawaited(_readMachineSection(machine, MachineSection.health)),
        );
      case MachineSection.vault:
      case MachineSection.tasks:
      case MachineSection.projects:
      case MachineSection.managing:
      case MachineSection.console:
        return const SizedBox.shrink();
    }
  }

  Widget _machinesFacts() {
    final opened = _opened();
    if (opened != null) return opened;
    final machines = widget.machines;
    final answering = machines.all
        .where((machine) => machines.watching(machine)?.reachability == Reachability.connected)
        .length;
    final read = answering > 0 && machines.all.every((machine) => machines.watching(machine)?.listRead ?? false);
    final rows = machinesPageRows(machines, _hostRuns);
    return FactsPage(
      title: 'My machines',
      highlight: widget.shell.highlight,
      settings: widget.settings,
      explanationId: 'machines',
      explanation: const [
        (
          title: 'What is in My machines?',
          words: 'Where work runs. Its projects are under My projects, and its work under Work.',
        ),
      ],
      facts: [
        (
          label: 'Machines',
          value:
              '${rows.preparations.length + listedMachines(machines).where((machine) => !rows.preparations.any((run) => run.name == machine.name)).length}',
          known: true,
        ),
        (label: 'State', value: '$answering answering · ${rows.preparations.length} in preparation', known: true),
        (
          label: 'Work',
          value: read
              ? '${_attention.machinesOnce.fold<int>(0, (sum, machine) => sum + (machines.watching(machine)?.tasks.length ?? 0))}'
              : 'not read — no complete answer from the machines',
          known: read,
        ),
        (
          label: 'Needs you',
          value: read ? '${_attention.needingSomebody}' : 'not read — no complete answer from the machines',
          known: read,
        ),
      ],
      commands: [
        ..._commands().where(
          (command) =>
              {'machines.add', 'refresh.all', 'everywhere.panic'}.contains(command.id) ||
              command.id == 'host.prepare' && _organization == null,
        ),
      ],
      primary: 'machines.add',
    );
  }

  /// What a machine's page says of its reach. A server prepared with no project has no daemon by design, which is
  /// not a fault, so it is never said to be not answering.
  static String _reachWords(Machine machine, FleetModel? fleet) => machine.serverOnly
      ? noProjectYet
      : fleet?.reachability == Reachability.connected
      ? 'Connected'
      : 'Not answering';

  Widget _machineFacts({bool managing = false, LeafHead? head}) {
    final machine = _pageMachine(widget.shell.itemMachine ?? widget.machines.current);
    final preparation = _hostRuns.preparing.where((run) => run.name == machine.name).firstOrNull;
    if (preparation != null) {
      final opened = _opened(on: machine);
      if (opened != null) return opened;
      return FactsPage(
        title: preparation.name,
        settings: widget.settings,
        explanationId: 'machine',
        explanation: pageWords['machine']!,
        highlight: widget.shell.highlight,
        facts: [
          (label: 'State', value: hostPreparationWords(preparation), known: true),
          (
            label: 'Setup',
            value: preparation.problem ?? preparation.session.fix ?? preparation.session.stepText,
            known: true,
          ),
        ],
        commands: _preparationCommands(preparation),
      );
    }
    final watched = widget.machines.all.contains(machine);
    final fleet = watched ? widget.machines.watching(machine) : null;
    final tools = watched ? _toolsFor(machine) : null;
    final ownVault = tools?.vault;
    Widget withStatus(Widget page) => !watched
        ? page
        : Column(
            children: [
              Expanded(child: page),
              StatusLine(
                fleet: fleet,
                operations: widget.operations,
                machine: machine.name,
                cannotNotify: widget.notifications.problem,
                highlighted: widget.shell.highlight == 'operations.show',
                onShowOperations: widget.shell.openOperations,
              ),
            ],
          );
    if (fleet case final ownFleet?) {
      _keepTheVaultButtonTrue(machine, ownFleet);
      if (ownFleet.refusal case final refusal?) return withStatus(RefusalView(refusal: refusal, fleet: ownFleet));
      final opened = _opened(on: machine);
      if (opened != null) return withStatus(opened);
    }
    final vault = ownVault?.about == machine.name ? ownVault?.state : null;
    final read = fleet?.listRead ?? false;
    if (managing && head != null && fleet != null && !(machine.hostCard != null && _organization != null)) {
      return withStatus(_managingPage(machine, fleet, tools!, vault, head));
    }
    final onePage = _onTheOrganizationsPage(machine);
    // The page's one head draws its explanation: the managing head where there is one, else the organization's page
    // of the machine where it is drawn in that, else this page's own.
    final explanationId = head != null
        ? machineSectionPageId(MachineSection.managing)
        : onePage
        ? null
        : 'machine';
    final page = FactsPage(
      embedded: onePage,
      title: machine.name,
      settings: explanationId == null ? null : widget.settings,
      explanationId: explanationId,
      explanation: explanationId == null ? const [] : pageWords[explanationId]!,
      head: head == null
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PageHead(
                  title: MachineSection.managing.label,
                  id: explanationId,
                  settings: widget.settings,
                  path: head.path,
                  pathKey: head.pathKey,
                  subtitle:
                      '${_reachWords(machine, fleet)}'
                      ' · Porelo ${fleet?.info?.version ?? 'not read'}',
                ),
                ...head.notices,
              ],
            ),
      // A machine with an organization's card is named, with its state and version, in its page's one head.
      identity: onePage
          ? null
          : Text('${machine.where}${machineKind(widget.machines, machine)}', key: const Key('machine-kind')),
      highlight: widget.shell.highlight,
      path: [(label: 'My machines', go: () => _chooseTreePlace(const ShellPlace(Section.machines), true))],
      busy: (fleet?.busy ?? false) || (ownVault?.busy ?? false),
      facts: [
        if (!onePage) ...[
          (label: 'Last read', value: 'not read — the connection does not report a read time', known: false),
          (
            label: 'Porelo',
            value: fleet?.info?.version ?? 'not read — Porelo has not answered',
            known: fleet?.info != null,
          ),
          (label: 'State', value: _reachWords(machine, fleet), known: true),
        ],
        (
          label: 'Vault',
          value: vault == null
              ? 'not read — this machine has not answered about its vault'
              : !vault.exists
              ? 'No vault yet'
              : vault.readable
              ? 'Open · ${vault.credentials.length} entries'
              : 'Shut · entry count not read',
          known: vault != null,
        ),
        (label: 'Tasks', value: read ? '${fleet?.tasks.length}' : 'not read — Porelo has not answered', known: read),
        (
          label: 'Projects',
          value: read ? '${projectsOnMachine(widget.machines, machine).length}' : 'not read — Porelo has not answered',
          known: read,
        ),
        (
          label: 'Health',
          value: tools?.readiness.health != null
              ? tools!.readiness.verdict
              : 'not read — run Check whether this machine can run anything',
          known: tools?.readiness.health != null,
        ),
        (
          label: 'Address',
          value: machine.where.isEmpty ? (machine.whyNotReachableHere ?? 'not stored in frontend.json') : machine.where,
          known: machine.where.isNotEmpty,
        ),
      ],
      commands: watched
          ? [
              for (final command in [..._machineMenu(on: machine), _machinePanic(machine)])
                if ({
                      'fleet.refresh',
                      'vault.shut',
                      'vault.passphrase',
                      'vault.make',
                      'machine.doctor',
                      'machine.panic',
                      'machine.stop',
                      'machine.clear',
                    }.contains(command.id) ||
                    command.id.contains('takeDown'))
                  if (command.id != 'vault.shut' || vault?.readable == true)
                    if (command.id != 'vault.passphrase' || vault?.readable != true)
                      command.unless(
                        command.id.startsWith('vault.') && vault == null
                            ? 'This machine has not answered about its vault.'
                            : null,
                      ),
            ]
          : [],
      primary: managing
          ? 'machine.stop'
          : vault?.readable == false
          ? 'vault.passphrase'
          : 'fleet.refresh',
      menuCommands: watched
          ? _machineMenu(on: machine)
                .where(
                  (command) =>
                      !{
                        'fleet.refresh',
                        'vault.shut',
                        'vault.passphrase',
                        'vault.make',
                        'machine.doctor',
                        'machine.stop',
                        'machine.clear',
                      }.contains(command.id) &&
                      !command.id.contains('takeDown'),
                )
                .map(
                  (command) => command.unless(
                    command.id.startsWith('vault.') && command.id != 'vault.show' && vault == null
                        ? 'This machine has not answered about its vault.'
                        : null,
                  ),
                )
                .toList()
          : [],
      tools: fleet != null && ownVault != null && vault != null ? _vaultButtonsFor(machine, fleet, ownVault) : null,
    );
    return withStatus(
      onePage
          ? _machineOnePage(machine.hostCard!.name, work: page, explanationId: head == null ? 'machine' : null)
          : page,
    );
  }

  /// A machine's managing page: its head once, its facts as four tiles, its actions with the
  /// reason a waiting one waits beside it, and what cannot be undone apart.
  Widget _managingPage(Machine machine, FleetModel fleet, MachineTools tools, VaultState? vault, LeafHead head) {
    final answering = fleet.reachability == Reachability.connected;
    final all = [..._machineMenu(on: machine), _machinePanic(machine)];
    Command noVault(Command command) => command.unless(
      command.id.startsWith('vault.') && command.id != 'vault.show' && vault == null
          ? 'This machine has not answered about its vault.'
          : null,
    );
    Command? byId(String id) => all.where((command) => command.id == id).map(noVault).firstOrNull;
    final actionIds = [
      'machine.doctor',
      'fleet.refresh',
      if (vault?.readable == true) 'vault.shut',
      if (vault != null && vault.exists && !vault.readable) 'vault.open',
      if (vault?.readable != true) 'vault.passphrase',
      // Made already is done: only a machine without one, or not read, is offered it.
      if (vault == null || !vault.exists) 'vault.make',
      'machine.stop',
    ];
    const dangerIds = {'machine.panic', 'machine.clear'};
    final placed = {...actionIds, ...dangerIds, 'vault.make', 'vault.shut', 'vault.passphrase', 'vault.open'};
    final readiness = tools.readiness;
    final health = readiness.health;
    final missing = readiness.probes.where((probe) => probe.stopsIt).map((probe) => probe.name).toList();
    final notFine = readiness.worthReading.map((probe) => probe.name).toList();
    final read = fleet.listRead;
    final readAt = howLongSince(
      _sectionReadAt[ShellPlace(Section.machine, machine: machine, machineSection: MachineSection.managing).key],
    );
    final kind = machine.kind == 'wsl'
        ? machine.where
        : machine.needsATunnel
        ? 'Over ssh'
        : 'This computer';
    return ManagingPage(
      busy: fleet.busy || tools.vault.busy,
      highlight: widget.shell.highlight,
      head: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHead(
            title: machine.name,
            id: machineSectionPageId(MachineSection.managing),
            settings: widget.settings,
            titleInAppBar: false,
            pathTitle: MachineSection.managing.label,
            path: head.path,
            pathKey: head.pathKey,
            titleChip: StateChip(answering ? 'Connected' : 'Not answering'),
            subtitle: '$kind · Porelo ${fleet.info?.version ?? 'not read'}',
          ),
          PageExplanation(
            id: machineSectionPageId(MachineSection.managing),
            settings: widget.settings,
            parts: pageWords[machineSectionPageId(MachineSection.managing)]!,
          ),
          ...head.notices,
        ],
      ),
      facts: [
        (
          id: 'connection',
          label: 'Connection',
          icon: Icons.lan_outlined,
          value: answering ? 'Connected' : 'Not answering',
          detail: machine.where,
          known: true,
          code: true,
        ),
        (
          id: 'vault',
          label: 'Vault',
          icon: Icons.key_outlined,
          value: vault == null
              ? 'not read'
              : !vault.exists
              ? 'None'
              : vault.readable
              ? 'Open'
              : 'Shut',
          detail: vault == null
              ? 'this machine has not answered about its vault'
              : !vault.exists
              ? 'No vault yet'
              : vault.readable
              ? counted(vault.credentials.length, 'entry', 'entries')
              : 'entry count not read',
          known: vault != null,
          code: false,
        ),
        (
          id: 'work',
          label: 'Work',
          icon: Icons.work_outline,
          value: read
              ? counted(fleet.tasks.where((task) => task.runningWork).length, 'task running', 'tasks running')
              : 'not read',
          detail: read
              ? counted(projectsOnMachine(widget.machines, machine).length, 'project', 'projects')
              : 'Porelo has not answered',
          known: read,
          code: false,
        ),
        (
          id: 'health',
          label: 'Health',
          icon: Icons.health_and_safety_outlined,
          value: health == null
              ? 'not read'
              : health.ready
              ? 'Can run work'
              : 'Cannot run work',
          detail: health == null
              ? 'run Check whether this machine can run anything'
              : missing.isNotEmpty
              ? 'Missing: ${missing.join(', ')}'
              : notFine.isNotEmpty
              ? 'Not fine: ${notFine.join(', ')}'
              : 'Nothing is missing',
          known: health != null,
          code: false,
        ),
      ],
      primary: 'machine.doctor',
      actions: [for (final id in actionIds) ?byId(id)],
      danger: [
        if (byId('machine.panic') case final panic?)
          (
            command: panic,
            title: 'Stop everything on this machine',
            words: 'Stops every task at once. Their work stays.',
            button: 'Stop everything',
          ),
        if (byId('machine.clear') case final clear?)
          (
            command: clear,
            title: 'Clear this machine of everything Porelo put there',
            words: 'Removes tasks, images and settings. Asks again before it starts.',
            button: 'Clear this machine…',
          ),
      ],
      menuTooltip: 'What ${machine.name} can be told to do',
      menuCommands: [
        for (final command in _machineMenu(on: machine))
          if (!placed.contains(command.id)) noVault(command),
      ],
      lastRead: readAt == null ? 'Last read: the connection does not report a read time.' : 'Last read: $readAt ago.',
    );
  }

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

  Widget _organizationsFacts({bool one = false}) => ListenableBuilder(
    listenable: Listenable.merge([?_organization, ?widget.identity]),
    builder: (context, _) {
      final organization = _organization;
      final opened = _opened();
      if (opened != null) return opened;
      final view = organization?.view;
      final card = view?.myCard;
      final title = one ? view?.name ?? 'Organization' : 'Organizations';
      return FactsPage(
        title: title,
        settings: widget.settings,
        highlight: widget.shell.highlight,
        // Organizations and one organization's page keep what was read of each apart.
        explanationId: one ? 'organization' : 'organizations',
        explanation: pageWords['organizations']!,
        warnings: [
          ?organization?.problem,
          if (view?.stale ?? false) 'The store could not be reached; these are the last facts read.',
          ...?view?.notes,
          if (one &&
              view != null &&
              view.isOwner &&
              view.owners.length == 1 &&
              !view.ownersWithBackup.contains(view.me))
            'Only owner, no backup key',
        ],
        path: one
            ? [(label: 'Organizations', go: () => _chooseTreePlace(const ShellPlace(Section.organizations), true))]
            : [],
        busy: organization?.busy ?? false,
        facts: [
          if (one)
            (
              label: 'Last read',
              value: organization?.readAt?.toLocal().toString() ?? 'not read — no organization answered',
              known: organization?.readAt != null,
            ),
          (
            label: 'Working in',
            value: view?.name ?? 'None read — ${organization?.problem ?? 'no organization is configured'}',
            known: view != null,
          ),
          (
            label: 'Your card',
            value: card == null ? 'not read — no card was read for this person' : '${view!.me} · ${card.standing.name}',
            known: card != null,
          ),
          if (one) ...[
            (
              label: 'Your role',
              value: view == null
                  ? 'not read — no organization answered'
                  : view.isOwner
                  ? 'Organization owner'
                  : view.isOrganizationAdmin
                  ? 'Organization Admin'
                  : 'Project and machine roles are listed on their pages',
              known: view != null,
            ),
            (
              label: 'People',
              value: view == null ? 'not read — no organization answered' : '${view.persons.length}',
              known: view != null,
            ),
            (
              label: 'Projects',
              value: view == null ? 'not read — no organization answered' : '${view.projects.length}',
              known: view != null,
            ),
            (
              label: 'Machines',
              value: view == null ? 'not read — no organization answered' : '${view.hosts.length}',
              known: view != null,
            ),
            (
              label: 'Organization owners',
              value: view == null ? 'not read — no organization answered' : '${view.owners.length}',
              known: view != null,
            ),
            (label: 'Kept in', value: view?.keptIn ?? 'not read — no organization answered', known: view != null),
            (
              label: 'Proposed cards',
              value: 'not read — the organization source does not list proposed cards',
              known: false,
            ),
          ],
        ],
        commands: [
          ..._organizationFactsCommands().where((command) => one || command.id != 'organization.refresh'),
          if (one &&
              view != null &&
              view.isOwner &&
              view.owners.length == 1 &&
              !view.ownersWithBackup.contains(view.me))
            Command(
              id: 'organization.owners',
              label: 'Look at the organization owners',
              group: 'Organization',
              home: Home.organizationRow,
              run: () => _chooseTreePlace(
                ShellPlace(
                  Section.organization,
                  organization: view.name,
                  organizationSection: OrganizationSection.owners,
                ),
                false,
              ),
            ),
        ],
        waiting: one
            ? ['Propose a card…', 'Accept a proposed card…', 'Leave ${view?.name ?? 'this organization'}…']
            : ['Join an organization…'],
        primary: view == null ? 'createOrganization' : 'chooseOrganization',
      );
    },
  );

  /// Where you are, and what belongs to no machine: the finder, another machine, options, about.
  PreferredSizeWidget _appBar(WindowSize size, List<Command> commands) {
    final machine = widget.machines.current;
    final project = _fleet?.selectedProject;
    final title = switch (widget.shell.section) {
      Section.machine =>
        widget.shell.place.machineSection?.labelOn(
              organizationCard: _hasMachineAdmins(widget.shell.place.machine ?? machine),
            ) ??
            (widget.shell.itemMachine ?? machine).name,
      Section.organization =>
        widget.shell.place.organizationSection?.label ??
            widget.shell.place.organization ??
            _organization?.view?.name ??
            'Organization',
      Section.project =>
        '${(widget.shell.itemMachine ?? machine).name} › ${widget.shell.itemProject ?? project?.label ?? ''}',
      // The menu row opened under Planning, so the title says which of its views is shown.
      Section.planning => switch (widget.shell.place.planningView) {
        PlanningView.board => 'Board',
        PlanningView.openWork => 'Open work',
      },
      Section.block => _blocks?.title(widget.shell.place) ?? '',
      final section => section.label,
    };
    return AppBar(
      // Keyed, so a walk can point at it when a narrow window keeps the rail behind it.
      leading: size.showsTreeBeside
          ? null
          : IconButton(
              key: const Key('open-rail'),
              focusNode: _menuFocus,
              tooltip: 'Open navigation menu',
              icon: const Icon(Icons.menu),
              onPressed: () => _scaffold.currentState?.openDrawer(),
            ),
      title: Text(title, key: const Key('app-title'), overflow: TextOverflow.ellipsis),
      actions: <Widget>[
        // Left of the actions from tablet width up, as on the desktop; on the phone after the ⋮.
        if (size != WindowSize.compact) _organizationButton(size),
        IconButton(
          key: const Key('stop-everywhere-bar'),
          tooltip: 'Stop everything on every machine',
          icon: Icon(Icons.pan_tool_outlined, color: Theme.of(context).colorScheme.error),
          onPressed: commands
              .where((command) => command.id == 'everywhere.panic' && command.available)
              .firstOrNull
              ?.run,
        ),
        if (!size.showsBarActions) ...[
          _barOverflow(commands),
          if (size == WindowSize.compact) _organizationButton(size),
        ],
        if (size.showsBarActions) ...[
          IconButton(tooltip: 'Find a command (Ctrl+K)', icon: const Icon(Icons.search), onPressed: _openFinder),
          IconButton(
            key: const Key('watch-another-machine'),
            tooltip: 'Watch another machine…',
            icon: const Icon(Icons.add_to_queue),
            onPressed: _addAMachine,
          ),
          // The rest of the title bar's Machines group beside watching one, which has its own button above; held back
          // unless the host admin's role is held.
          for (final command in commands)
            if (command.home == Home.appBar && command.group == 'Machines' && command.id != 'machines.add')
              IconButton(
                key: Key(command.id),
                tooltip: command.available ? command.label : '${command.label} - ${command.unavailable}',
                icon: const Icon(Icons.dns_outlined),
                onPressed: command.available ? command.run : null,
              ),
          _optionsMenu(commands),
          if (widget.walk case final walk?)
            ListenableBuilder(
              listenable: walk,
              builder: (context, _) => walk.hidden
                  ? IconButton(
                      key: const Key('walk-show'),
                      tooltip: 'Show the guided walk${walk.title.isEmpty ? '' : ': ${walk.title}'}',
                      icon: const Icon(Icons.assistant_direction_outlined),
                      onPressed: walk.show,
                    )
                  : const SizedBox.shrink(),
            ),
          IconButton(
            key: const Key('about'),
            tooltip: 'About Porelo',
            icon: const Icon(Icons.info_outline),
            onPressed: _showAbout,
          ),
        ],
      ],
    );
  }

  /// A log's entry by its file alone, never its folder; a planner that names none says so.
  static String _logFileWords(Command command) {
    final at = command.label.indexOf(': ');
    if (at < 0) return 'The planner’s log: not named yet';
    final file = command.label.substring(at + 2).split(RegExp(r'[/\\]')).last;
    return file.isEmpty ? command.label : file;
  }

  /// The settings menu, the tune icon: what has alternatives (appearance, refresh, log level, the logs) is one entry
  /// opening a submenu of them, the one in force checked; the rest are single entries. The commands keep their whole
  /// labels for the finder; the menu shows only the part after the group's name.
  Widget _optionsMenu(List<Command> commands) {
    List<Command> inGroup(String group) => [
      for (final command in commands)
        if (command.home == Home.appBar && command.group == group) command,
    ];
    final options = inGroup('Options');
    final logs = inGroup(logsGroup);
    bool startsWith(Command command, String prefix) => command.id.startsWith(prefix);

    Widget entry(Command command, String label, {bool? mark}) => MenuItemButton(
      key: Key(command.id),
      leadingIcon: mark == null ? null : Icon(mark ? Icons.check : null),
      onPressed: command.available ? command.run : null,
      child: Text(label),
    );
    String after(Command command) {
      final at = command.label.indexOf(': ');
      return at < 0 ? command.label : command.label.substring(at + 2);
    }

    Widget submenu(String name, List<Widget> children) => SubmenuButton(menuChildren: children, child: Text(name));
    String fileOf(Command command) => _logFileWords(command);

    final appearance = options.where((command) => startsWith(command, 'appearance.')).toList();
    final refresh = options.where((command) => startsWith(command, 'refresh.every/')).toList();
    final others = options.where((command) => !appearance.contains(command) && !refresh.contains(command));
    final levels = logs.where((command) => startsWith(command, 'log.level.') && command.id != 'log.level.planner');
    final files = logs.where((command) => command.id == 'log.window' || command.id == 'log.planner');
    final levelNote = logs.where((command) => command.id == 'log.level.planner');

    return MenuAnchor(
      menuChildren: [
        _zoomRow(focus: _firstChoiceFocus),
        if (appearance.isNotEmpty)
          submenu('Appearance', [for (final c in appearance) entry(c, after(c), mark: c.checked ?? false)]),
        if (refresh.isNotEmpty)
          submenu('Refresh automatically', [for (final c in refresh) entry(c, after(c), mark: c.checked ?? false)]),
        for (final c in others) entry(c, c.label, mark: c.checked),
        if (levels.isNotEmpty || levelNote.isNotEmpty)
          submenu('Log level', [
            for (final c in levels) entry(c, after(c), mark: c.checked ?? false),
            for (final c in levelNote) MenuItemButton(key: Key(c.id), child: Text(c.label)),
          ]),
        if (files.isNotEmpty) submenu(logsGroup, [for (final c in files) entry(c, fileOf(c))]),
      ],
      // Opened from the keyboard, the arrows walk the menu from its button, never the page behind it.
      childFocusNode: _optionsFocus,
      onOpen: _optionsOpened,
      builder: (context, controller, _) => Listener(
        onPointerDown: (_) => _optionsByPointer = true,
        // The press's tap, which opens the menu, runs right after its release; a press that opens nothing, as one slid
        // off the button, leaves no mark for the keyboard's next opening.
        onPointerUp: (_) => scheduleMicrotask(() => _optionsByPointer = false),
        onPointerCancel: (_) => _optionsByPointer = false,
        child: IconButton(
          key: const Key('options-menu'),
          focusNode: _optionsFocus,
          tooltip: 'Options',
          icon: const Icon(Icons.tune),
          onPressed: () => controller.isOpen ? controller.close() : controller.open(),
        ),
      ),
    );
  }

  /// Gives the menu's first entry the keyboard only where the keyboard opened it: a menu a pointer opened shows no
  /// entry as focused, so Enter must not press one. Once the menu closes, its focus scope gives the keyboard back to
  /// where it was.
  void _optionsOpened() {
    final byPointer = _optionsByPointer;
    _optionsByPointer = false;
    if (byPointer) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _firstChoiceFocus.context != null) _firstChoiceFocus.requestFocus();
    });
  }

  /// The zoom as a browser shows it: smaller, the size in force (pressed, the usual size), larger. The menu closes
  /// when the window is drawn at another size, as it does when the window is resized; the keys say how to go on
  /// without it: Ctrl+Minus, Ctrl+0 and Ctrl+Plus.
  Widget _zoomRow({FocusNode? focus}) => ListenableBuilder(
    listenable: widget.settings,
    builder: (context, _) {
      final settings = widget.settings;
      final percent = settings.zoomPercent;
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.normal),
        // Wraps rather than overflows where a narrow, zoomed window leaves it less room than its words and buttons.
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: Space.small,
          children: [
            const Text('Zoom'),
            IconButton(
              key: const Key('zoom-out'),
              tooltip: 'Smaller (Ctrl+Minus)',
              icon: const Icon(Icons.remove),
              onPressed: percent > Settings.zoomSteps.first ? settings.zoomOut : null,
            ),
            Tooltip(
              message: 'Usual size (Ctrl+0)',
              child: TextButton(
                key: const Key('zoom-reset'),
                focusNode: focus,
                onPressed: settings.zoomReset,
                child: Text('$percent %'),
              ),
            ),
            IconButton(
              key: const Key('zoom-in'),
              tooltip: 'Larger (Ctrl+Plus)',
              icon: const Icon(Icons.add),
              onPressed: percent < Settings.zoomSteps.last ? settings.zoomIn : null,
            ),
          ],
        ),
      );
    },
  );

  /// Closes the drawer the tree is in, when it is in one, before going where it was asked.
  void _leaveDrawer() {
    final scaffold = _scaffold.currentState;
    if (scaffold != null && scaffold.isDrawerOpen) scaffold.closeDrawer();
  }

  String? _treeMachineState(Machine machine) {
    if (!widget.machines.all.contains(machine)) return 'Not connected yet';
    if (machine.serverOnly) return noProjectYet;
    final tunnel = widget.machines.tunnels.of(machine);
    return railMachineState(
      reach: widget.machines.watching(machine)?.reachability ?? Reachability.unreachable,
      problem: tunnel?.problem,
      admitting: tunnel?.admitting ?? false,
    );
  }

  /// The daily work, what needs a person, and setting up apart under them.
  Widget _rail(double width) => ListenableBuilder(
    listenable: Listenable.merge(<Listenable>[
      _attention,
      widget.shell,
      _forges,
      widget.machines,
      _hostRuns,
      _workView,
      ?_planning,
      ?_planning?.review,
      ?_planning?.open,
      ?_blocks?.railChanges,
      ?_organization,
      _forgeRecords,
      for (final machine in widget.machines.all) ?widget.machines.watching(machine),
    ]),
    builder: (context, _) {
      final rows = machinesPageRows(widget.machines, _hostRuns);
      final projectsRead =
          widget.machines.all.any(
            (machine) => widget.machines.watching(machine)?.reachability == Reachability.connected,
          ) &&
          _attention.machinesOnce.every((machine) => widget.machines.watching(machine)?.listRead ?? false);
      return ShellRail(
        section: widget.shell.section,
        place: widget.shell.place,
        foldedOpen: widget.shell.foldedOpen,
        onFold: widget.shell.toggleFold,
        onPlace: _chooseTreePlace,
        organizations: [?_organization?.view],
        organizationsKnown: _organization == null || _organization.view != null || _organization.noOrganization,
        machinesWithSections: {
          for (final machine in widget.machines.all)
            if (!rows.preparations.any((run) => run.name == machine.name)) machine.name,
        },
        machinesWithAdmins: {
          for (final machine in widget.machines.all)
            if (_hasMachineAdmins(machine)) machine.name,
        },
        machineEntries: [
          for (final run in rows.preparations)
            (
              machine:
                  widget.machines.all.where((machine) => machine.name == run.name).firstOrNull ??
                  Machine(name: run.name, socketPath: ''),
              state: hostPreparationWords(run),
            ),
          for (final machine in listedMachines(widget.machines))
            if (!rows.preparations.any((run) => run.name == machine.name))
              (machine: machine, state: _treeMachineState(machine)),
        ],
        running: !_attention.workRead()
            ? null
            : <int>[
                for (final machine in _attention.machinesOnce)
                  widget.machines.watching(machine)?.tasks.where((task) => task.runningWork).length ?? 0,
              ].fold<int>(0, (sum, each) => sum + each),
        work: _attention.workCount,
        planningCounted: _planningReached,
        needing: _attention.needingCount,
        reviewing: _planningReached ? _planning?.review.value : null,
        onReviewing: _openReview,
        openWork: _planningReached ? _planning?.open.value : null,
        blocks: _blocks?.rows ?? const [],
        badges: _blocks?.badges ?? const [],
        onBadge: (block, badge) =>
            _chooseTreePlace(ShellPlace(Section.block, block: block, blockPlace: badge.place), false),
        machines:
            rows.preparations.length +
            listedMachines(widget.machines)
                .where((row) => !rows.preparations.any((run) => run.name == row.name))
                .length,
        projects: _organization != null && _organization.view == null || _organization == null && !projectsRead
            ? null
            : projectsInRail(
                _organization?.view,
                fromOrganization: _organization != null,
                onMachines: _organization?.view != null
                    ? myMachineProjects(_organization!.view!, widget.machines).length
                    : listedMachines(widget.machines)
                          .fold<int>(0, (count, machine) => count + projectsOnMachine(widget.machines, machine).length),
              ),
        forges: !_forges.loaded || _forges.busy ? null : listedForges(_forges.allEntries, _heldConnections).length,
        machineForges: !_forges.loaded || _forges.busy
            ? null
            : forgesOnlyMachinesKeep(
                forgesKeptByMachines(_forgeRecords.kept, _watchedNames),
                listedForges(_forges.allEntries, _heldConnections),
              ),
        machinesNotRead: machinesNotRead(_forgeRecords.kept, _watchedNames),
        width: width,
        onGo: _goToSection,
        onRefresh: () => unawaited(_refreshAll()),
        onStopEverywhere:
            widget.machines.all.any((each) => widget.machines.watching(each)?.reachability == Reachability.connected)
            ? _stopEverywhere
            : null,
      );
    },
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
    widget.shell.goTo(section);
  }

  /// Every project on every machine, and the ways to set one up: setting up, out of the daily way.
  /// Today's list of a machine's projects, with the way back to the organization's where it is opened from there.
  /// What the page [id] is for, in [parts], above [page]. Its `i` stands on the list titled [title]; where
  /// the page has no such list, [ownHead] gives it a head of its own.
  Widget _explained(
    String id,
    String title,
    List<({String title, String words})> parts,
    Widget page, {
    bool ownHead = false,
    bool wordsInPage = false,
  }) => PageExplanationScope(
    title: title,
    id: id,
    settings: widget.settings,
    parts: id == 'forges' || id == 'projects' || id == 'needs-you' ? parts : const [],
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (ownHead) PageHead(title: title, id: id, settings: widget.settings),
        if (!wordsInPage && id != 'forges' && id != 'projects' && id != 'needs-you')
          PageExplanation(key: ValueKey<String>('explanation $id'), id: id, settings: widget.settings, parts: parts),
        Expanded(child: page),
      ],
    ),
  );

  /// [page], a single list drawn as a leaf, with the `i` and the words of the page [id] on that list's head.
  Widget _explainedLeaf(String id, Widget page) =>
      PageExplanationScope(title: '', id: id, settings: widget.settings, parts: pageWords[id]!, child: page);

  /// [page], opened over the frame, with the `i` and the words of the page [id] on its pane's head.
  Widget _explainedHead(String id, Widget page) => PageExplanationScope(
    title: '',
    id: id,
    settings: widget.settings,
    parts: pageWords[id]!,
    onHead: true,
    child: page,
  );

  Widget _explainedProjects(Widget page) =>
      _explained('projects', 'My projects', const <({String title, String words})>[
        (
          title: 'What is in My projects?',
          words: 'How work runs: its repositories, who reviews what it pushes, whom it may talk to.',
        ),
      ], page);

  Widget _projectsPage() =>
      _opened() ??
      (_organization == null
          ? null
          : _organizationProject != null
          ? _organizationProjects(_organization)
          : _explainedProjects(_organizationProjects(_organization))) ??
      _explainedProjects(
        ListenableBuilder(
          listenable: Listenable.merge(<Listenable>[
            _attention,
            widget.notifications,
            for (final machine in widget.machines.all) ?widget.machines.watching(machine),
          ]),
          builder: (context, _) => ProjectsPage(
            machines: widget.machines,
            muted: widget.notifications.muted,
            highlight: widget.shell.highlight,
            onShown: widget.shell.shown,
            onProject: (machine, project) {
              _openPageProject(machine, project);
            },
            menuFor: _pageProjectCommands,
            waits: (machine, project) => _waitWords(machine, project.name),
          ),
        ),
      );

  /// How the work page was left, kept here so it stays while something takes its place.
  final WorkView _workView = WorkView();

  /// Every piece of work on every machine, or what is open over it.
  Widget _workArea({Machine? onlyMachine}) {
    // A refusal takes the place of the page, as on the machine's: a removal the machine refused,
    // said only in the status line, looked like nothing happening (walk 9).
    final ownFleet = onlyMachine == null ? _fleet : widget.machines.watching(onlyMachine);
    final opened = switch ((ownFleet, ownFleet?.refusal)) {
      (final fleet?, final refusal?) => RefusalView(refusal: refusal, fleet: fleet),
      _ => _opened(on: onlyMachine),
    };
    // Nothing tells of a refusal but the drawing of it, and what took the page's place took the session's.
    if (opened != null) WidgetsBinding.instance.addPostFrameCallback((_) => _leaveTheSessionWithItsPage());
    final page =
        opened ??
        WorkPage(
          head: onlyMachine == null
              ? PageHead(title: 'Work', id: 'work', settings: widget.settings)
              : PageHead(
                  title: MachineSection.tasks.label,
                  id: machineSectionPageId(MachineSection.tasks),
                  settings: widget.settings,
                  path: _machineSectionPath(onlyMachine),
                  pathKey: ValueKey('machine-section-path ${onlyMachine.name}'),
                ),
          explanation: onlyMachine == null
              ? PageExplanation(
                  id: 'work',
                  settings: widget.settings,
                  parts: const <({String title, String words})>[
                    (
                      title: 'What is Work?',
                      words:
                          'All work on your machines: what is running, what has stopped, and the way to its terminal.',
                    ),
                  ],
                )
              : PageExplanation(
                  id: machineSectionPageId(MachineSection.tasks),
                  settings: widget.settings,
                  parts: pageWords[machineSectionPageId(MachineSection.tasks)]!,
                ),
          view: _workView,
          listFocus: _openedFocus,
          reveal: switch (_fleet?.selectedTask) {
            final task? when widget.shell.highlight != null => '${widget.machines.current.name}/${task.name}',
            _ => null,
          },
          machines: widget.machines,
          onlyMachine: onlyMachine,
          attention: _attention,
          onNewWork:
              (onlyMachine == null
                  ? widget.machines.all.any(
                      (each) => widget.machines.watching(each)?.reachability == Reachability.connected,
                    )
                  : widget.machines.all.contains(onlyMachine) &&
                        widget.machines.watching(onlyMachine)?.reachability == Reachability.connected)
              ? () => unawaited(_newWork(on: onlyMachine))
              : null,
          newWorkUnavailable: onlyMachine == null ? 'no machine answers.' : '${onlyMachine.name} is not answering.',
          onAddAMachine: _addAMachine,
          running: (context) => RunningView(
            machines: widget.machines,
            onlyMachine: onlyMachine,
            attention: _attention,
            view: _workView,
            sessions: widget.sessions,
            logs: widget.logs,
            focusNode: _openedFocus,
            onAnswer: () => widget.shell.goTo(Section.attention),
            onReadLog: _readLogOf,
            onImageSettings: _showImageSettings,
          ),
          tile: _workRow,
        );
    // What an action from a tile said, of the machine it acted on: the work page has tiles of every
    // machine, and an answer nobody saw was an action that seemed to do nothing.
    final machine = onlyMachine ?? widget.machines.current;
    return Column(
      children: <Widget>[
        Expanded(child: page),
        StatusLine(
          fleet: ownFleet,
          operations: widget.operations,
          machine: machine.name,
          cannotNotify: widget.notifications.problem,
          highlighted: false,
          onShowOperations: widget.shell.openOperations,
        ),
      ],
    );
  }

  /// One row of the list of work.
  Widget _workRow(Tile tile) {
    final task = tile.task;
    final selected =
        task != null && widget.machines.current == tile.machine && tile.fleet.selectedTask?.name == task.name;
    final place = task == null ? null : WorkView.placeOf(tile.machine.name, task.name);
    return WorkRow(
      tile: tile,
      actions: task == null ? const <Command>[] : _tileActions(tile),
      terminalEnded: task != null && _workView.terminalEnded(tile.machine.name, task),
      selected: selected,
      // Where the finder went to one of its commands, the selected work's menu shows it.
      highlight: selected ? widget.shell.highlight : null,
      onShown: widget.shell.shown,
      onSelect: task == null ? null : () => _actOn(tile),
      onFollow: place == null ? null : () => _workView.showTab(place),
      onNewTerminal: task == null ? null : () => _workView.showNewTerminal(tile.machine.name, task),
      onReadLog: task == null ? null : () => _readLogOf(tile),
      onImageSettings: task == null ? null : () => _showImageSettings(tile),
      onSeeInNeedsYou: () => widget.shell.goTo(Section.attention),
      settings: widget.machines.settings,
      blockTasks: _blockTasks,
    );
  }

  /// Shows what a row's image was built with, read from its own machine.
  void _showImageSettings(Tile tile) {
    final task = tile.task;
    if (task == null) return;
    unawaited(showImageSettings(context, backend: tile.fleet.backend, task: task.name));
  }

  /// Opens a log of [tile]'s work: what its agent wrote where it wrote one, or the ones it has to choose
  /// from, since work in a terminal writes none of its own. Opening it is seeing how the work ended.
  void _readLogOf(Tile tile) {
    final task = tile.task;
    if (task == null) return;
    _attention.putAwayTheEnd(tile);
    _actOn(tile);
    if (task.mode == Mode.unattended) {
      _enlargeConsole(tile);
    } else {
      unawaited(_askWhichLog(task));
    }
  }

  /// Starts new work: where first, when there is more than one machine that answers.
  Future<void> _newWork({Machine? on, bool askTheProject = false}) => NewWork(widget.machines).start(
    on: on,
    askTheProject: askTheProject,
    askWhere: (answering) => showDialog<Machine>(
      context: context,
      builder: (context) => SimpleDialog(
        key: const Key('new-work-where'),
        title: const Text('Where should it run?'),
        children: <Widget>[
          for (final machine in answering)
            SimpleDialogOption(
              key: ValueKey<String>('new-work-on ${machine.name}'),
              onPressed: () => Navigator.of(context).pop(machine),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: Space.tight),
                child: Text(machine.name),
              ),
            ),
        ],
      ),
    ),
    askWhichProject: (where, projects) => showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        key: const Key('new-work-project'),
        title: Text('In which project, on ${where.name}?'),
        children: <Widget>[
          for (final project in projects)
            SimpleDialogOption(
              key: ValueKey<String>('new-work-in ${project.name}'),
              onPressed: () => Navigator.of(context).pop(project.name),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: Space.tight),
                child: Text(project.label),
              ),
            ),
          SimpleDialogOption(
            key: const ValueKey<String>('new-work-in $defaultProject'),
            onPressed: () => Navigator.of(context).pop(defaultProject),
            child: const Padding(
              padding: EdgeInsets.symmetric(vertical: Space.tight),
              child: Text('Default'),
            ),
          ),
        ],
      ),
    ),
    takesNoWork: _takesNoWork,
    notWatchedYet: _notWatchedYet,
    startInDefault: _startInDefault,
    startWork: ({onChangeProject}) => _startWork(onChangeProject: onChangeProject),
    stillThere: () => mounted,
  );

  /// What needs a person. A tile leads to where its work lives.
  Widget _needsYou() {
    final opened = _opened();
    if (opened != null) return opened;
    return _explained(
      'needs-you',
      'Needs you',
      const <({String title, String words})>[
        (
          title: 'What is Needs you?',
          words: 'What waits for a person: questions, reviews and work that stopped. Nothing else asks for your attention.',
        ),
      ],
      Focus(
        focusNode: _openedFocus,
        child: AttentionView(
          onOpened: () {
            for (final machine in widget.machines.all) {
              widget.machines.watching(machine)?.mailboxes.askAgain();
              widget.machines.watching(machine)?.pullRequests.askAgain();
            }
          },
          attention: _attention,
          lead: _needsYouLead,
          onCreateRepository: (project) {
            if (_organization case final organization?) {
              unawaited(
                showDialog<void>(context: context, builder: (_) => CreateRepositoryDialog(organization, project)),
              );
            }
          },
          onGiveToken: (host) {
            setState(() {
              _organizationHostFrom = const ShellPlace(Section.attention);
              _organizationHost = host;
            });
            widget.shell.goTo(Section.machines);
          },
          onOpenHost: (project) {
            final run = _hostRuns.of(project);
            if (run != null) unawaited(_openHostRun(run));
          },
          unlockFor: _unlockFor,
          forgeTokens: _forgeTokens,
          openVaultFor: _openVaultForPullRequests,
          onRemoveProject: (machine, project) {
            final fleet = widget.machines.watching(machine);
            if (fleet == null) return _notWatchedYet(machine);
            unawaited(_previewProjectRemoval(fleet, project.name));
          },
          whyNoRemoval: _whyNoRemoval,
          onDecide: (tile, prompt, {required allow}) =>
              tile.fleet.clearance.decide(tile.fleet.backend, prompt, allow: allow),
          onOpenOperation: (operation) => widget.shell.openOperation(operation.id),
          actionsFor: _tileActions,
          onSelect: _goToWork,
          onReadLog: _readLogOf,
          onReview: (tile) {
            _actOn(tile);
            unawaited(_openTheGate(tile.task));
          },
        ),
      ),
    );
  }

  /// Whether *Running* is what is on screen, the one place a terminal is: nothing opened or refused in
  /// its place.
  bool get _runningIsShown =>
      (widget.shell.section == Section.work ||
          widget.shell.section == Section.machine && widget.shell.place.machineSection == MachineSection.tasks) &&
      _workView.running &&
      !widget.shell.anythingOpen &&
      (widget.shell.section != Section.machine || widget.machines.all.contains(widget.shell.place.machine)) &&
      (widget.shell.section == Section.machine && widget.shell.place.machine != null
              ? widget.machines.watching(widget.shell.place.machine!)?.refusal
              : _fleet?.refusal) ==
          null;

  /// Leaving the tab's page leaves its session: the agent runs on, and coming back opens it again.
  void _leaveTheSessionWithItsPage() {
    if (widget.sessions.any && !_runningIsShown) unawaited(widget.sessions.leave());
  }

  /// Leaves the wait on the sign-in a failed start offered once its view is no longer open: **the sign-in goes on**
  /// on the machine, which is said; opened again, the view offers it again.
  void _leaveTheSignInsWithTheirView() {
    final open = switch (widget.shell.opened) {
      OperationOpened(:final id) => id,
      _ => null,
    };
    for (final MapEntry(key: id, value: signIn) in _signInsAfterAFailedStart.entries) {
      // Whatever is still out is left too, a start or a question among them: its late answer opens nothing.
      if (id == open || !(signIn.out || signIn.attaching)) continue;
      final left = signIn.leave();
      final machine = widget.machines.all.where((each) => each.name == signIn.machine).firstOrNull;
      if (left != null && machine != null) _say(left, on: machine);
    }
  }

  /// One machine: its title and menu, then its projects and work, then what it ran.
  Widget _machineArea() {
    final machine = widget.machines.current;
    final fleet = _fleet;
    final highlight = widget.shell.highlight;
    // A refusal takes the place of whatever was open: it is the most important thing on the
    // screen until somebody has decided about it.
    final opened = switch ((fleet, fleet?.refusal)) {
      (final fleet?, final refusal?) => RefusalView(refusal: refusal, fleet: fleet),
      _ => _opened(),
    };
    _keepTheVaultButtonTrue(machine, fleet);
    return Column(
      children: <Widget>[
        Expanded(child: opened ?? _machineBody(machine, fleet, highlight)),
        StatusLine(
          fleet: fleet,
          operations: widget.operations,
          machine: machine.name,
          cannotNotify: widget.notifications.problem,
          highlighted: highlight == 'operations.show',
          onShowOperations: widget.shell.openOperations,
        ),
      ],
    );
  }

  /// Running work on every project, or the selected project with its work under its header.
  void _openPageMachine(Machine machine, {ShellPlace? from}) {
    _organizationHostFrom = from;
    machine = _pageMachine(machine);
    if (widget.machines.all.contains(machine)) widget.machines.select(machine);
    widget.shell.openMachine(machine);
  }

  /// The machine place a project's page was opened from, where it was: the page is then what of the project is on that
  /// machine, and goes back there.
  ShellPlace? _projectFrom;

  /// What `default` holds on each machine, by its name, as read for the page of `default` open at [_inDefaultAt]; an
  /// entry with no list is being read.
  final _inDefault = <String, List<DefaultRepository>?>{};

  /// The place the page of `default` was open at when [_inDefault] was read: opened again, it is read again.
  ShellPlace? _inDefaultAt;

  /// The machines, by name, a repository is being taken out of `default` on: one at a time, as the dialog does.
  final _takingOutOfDefault = <String>{};

  /// What `default` holds on [machine], read once its page is drawn at this place, and again after each removal.
  List<DefaultRepository>? _inDefaultOn(Machine machine) {
    if (!identical(_inDefaultAt, widget.shell.place)) {
      _inDefaultAt = widget.shell.place;
      _inDefault.clear();
    }
    if (!_inDefault.containsKey(machine.name)) {
      _inDefault[machine.name] = null;
      unawaited(_readDefault(machine));
    }
    return _inDefault[machine.name];
  }

  Future<void> _readDefault(Machine machine) async {
    final at = _inDefaultAt;
    try {
      final backend = widget.machines.watching(machine)?.backend;
      if (backend == null) return;
      final found = await backend.defaultRepositories();
      if (mounted && identical(at, _inDefaultAt)) setState(() => _inDefault[machine.name] = found);
    } on Object catch (error) {
      // Each row says its upstream alone, as the machine's list of projects gives it; read again when the page is
      // opened again or a repository is taken out.
      if (mounted && identical(at, _inDefaultAt)) {
        _say('${machine.name} did not say what default holds: $error', on: machine);
      }
    }
  }

  /// Takes [repository] out of `default` on [machine] from its row, says what that came to, and reads again.
  Future<void> _takeOutOfDefault(Machine machine, String repository) async {
    // A second one while the first runs would answer "not in default any more" over the first one's words.
    final fleet = widget.machines.watching(machine);
    if (fleet == null) return _notWatchedYet(machine);
    if (!_takingOutOfDefault.add(machine.name)) return;
    setState(() {});
    String said;
    try {
      said = (await takeOutOfDefault(fleet.backend, machine.name, repository)).words;
    } on Exception catch (error) {
      said = '$repository could not be taken out of default on ${machine.name}: $error';
    } finally {
      _takingOutOfDefault.remove(machine.name);
      if (mounted) setState(() {});
    }
    await _readDefault(machine);
    // Refreshed first: a refresh announces itself, and the answer should be said last.
    await fleet.refresh();
    fleet.say(said);
  }

  /// The place the project's page was opened at from [_projectFrom]: any other way to the page, as the finder's, makes a
  /// new place and forgets the machine.
  ShellPlace? _projectOpenedAt;

  void _openPageProject(Machine machine, String project, {ShellPlace? from}) {
    machine = _pageMachine(machine);
    // An action on the open page opens it again: it keeps where it came from.
    final same =
        widget.shell.section == Section.project &&
        widget.shell.itemMachine == machine &&
        widget.shell.itemProject == project;
    if (!same) _projectFrom = from;
    if (widget.machines.all.contains(machine)) {
      widget.machines.select(machine);
      widget.machines.watching(machine)?.selectProject(project);
    }
    widget.shell.openProject(machine, project);
    _projectOpenedAt = widget.shell.place;
  }

  Machine _pageMachine(Machine machine) =>
      widget.machines.all
          .where((watched) => watched.name == machine.name && watched.socketPath == machine.socketPath)
          .firstOrNull ??
      machine;

  List<Command> _pageProjectCommands(Machine machine, ProjectOnScreen project) {
    final watched = widget.machines.all.contains(machine);
    final answering = watched && widget.machines.watching(machine)?.reachability == Reachability.connected;
    final waits = _waitWhyNot(machine, project.name);
    final openWork = Command(
      id: 'work.start',
      label: 'Start work',
      group: 'Projects',
      home: Home.projectMenu,
      unavailable: !answering
          ? 'This machine is not connected.'
          : project.name == defaultProject
          ? null
          // The machine takes nothing of a project before it has its token: a start would be refused.
          : waits ??
                (project.canBeActedOn || project.project.carried
                    ? StartWork.whyNot(project.project)
                    : 'This project is not on this machine.'),
      run: () {
        _openPageProject(machine, project.name);
        unawaited(project.name == defaultProject ? _startInDefault() : _startWork());
      },
    );
    return [
      openWork,
      ?_giveTokenFor(machine, project.name),
      projectWorkCommand(
        open: () {
          _workView.showList(searchFor: project.name == defaultProject ? WorkRow.projectOf(null) : project.name);
          widget.shell.goTo(Section.work);
        },
      ),
      if (watched)
        ..._projectMenu(
          project,
          on: machine,
        ).where((command) => project.name != defaultProject || command.id != 'project.clear'),
      if (watched) ..._centralCommands(machine, project, answering: answering),
    ];
  }

  /// *Bring it to central…* for [project] on [machine], and, once the machine said it holds no central token, the way
  /// to store it there; [answering] is whether the machine answers now. Hidden where it is no host of the project.
  ///
  /// [heard] is what the host said of how far it has come, where the page read it; the host's last word otherwise.
  List<Command> _centralCommands(
    Machine machine,
    ProjectOnScreen project, {
    required bool answering,
    HostProgress? heard,
  }) {
    final progress = (heard ?? _heardFrom(machine))?.of(project.name);
    final listed = project.project.repositoryStates;
    final carriedAlone = _onTheOrganizationsPage(machine)
        ? _organization?.view?.hosts
              .where((each) => each.name == machine.hostCard!.name)
              .firstOrNull
              ?.repositories[project.name]
        : null;
    final ahead = aheadOfCentral(
      listed: listed,
      progress: progress,
      carriedAlone: carriedAlone,
      atCentral: _centralReleases.atCentral(machine.name, project.name),
    );
    final refusal = _centralReleases.said(machine.name, project.name)?.refusal;
    final store = refusal?.kind == 'MissingCentralToken' && refusal!.storeCommand.isNotEmpty
        ? onTheMachine(machine, refusal.storeCommand, terminal: true)
        : null;
    return [
      bringToCentralCommand(
        ahead: ahead,
        hidden: project.name == defaultProject || !saysOfCentral(listed: listed, progress: progress),
        running: _centralReleases.running(machine.name, project.name),
        unavailable: answering ? null : 'This machine is not connected.',
        run: () => unawaited(_bringToCentral(machine, project.name, ahead)),
      ),
      if (store != null)
        storeCentralTokenCommand(
          credential: refusal!.credential,
          unavailable: answering ? null : 'This machine is not connected.',
          run: () => unawaited(
            runInATerminal(
              context,
              title:
                  'Store ${refusal.credential.isEmpty ? 'the central token' : refusal.credential} on ${machine.name}',
              explanation:
                  'Type or paste your token for the central forge into the terminal. It goes straight to the '
                  'machine and never through this program, and nothing here keeps it. Then bring it to central again.',
              machine: machine,
              command: store,
              open: widget.sessions.openTerminal,
            ),
          ),
        ),
    ];
  }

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
    machines: widget.machines,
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

  /// Every source of a forge token asked for [host], and the one the person chooses given.
  HostTokenStep _hostTokenStep(String host) {
    final view = _organization?.view;
    return HostTokenStep(
      host: host,
      sources: HostTokenSources(
        forge: organizationForgeName(view),
        repository: view?.address,
        address: organizationKeptTokenAddress(view),
        declarations: () => readThisComputersDeclarations(localBackend: widget.thisComputer()),
        hasKept: _forges.hasToken,
        secrets: () => centralToken(widget.settings.secretsFile, desk.environment),
      ),
      connect: () => _connectHost(host),
      give: (answer) async {
        final refused = await _giveTokenFrom(host, answer);
        // A token taken brings the project's read keys onto the host: the vault keeps its identity as it stands now.
        if (refused == null) unawaited(_hostRuns.keepIdentity(host));
        return refused;
      },
      heard: () async => _hostConnections?.tokenTaken(host),
    );
  }

  /// Gives a machine the token once at a time, wherever asked from; a given token has the machine asked again by the
  /// token's step, which every page showing it hears.
  late final _tokens = TokenGiving(_giveHostTokenNow);

  /// The row's *Give it your token…*, never twice at once to one machine: see [_giveHostTokenNow].
  Future<String?> _giveHostToken(String host, {bool atOnce = false}) => _tokens.give(host, atOnce: atOnce);

  /// The token this computer's Porelo-Vault declares, handed on by itself where a host this person administers waits
  /// for it for a project, once per wait.
  late final _declaredHandOn = DeclaredHandOn(_handOnDeclaredNow);

  /// Hands [host] the declared token without the token's page, as one of [_tokens]: where none is declared, nothing
  /// opens and the rows ask as before.
  Future<HandOn> _handOnDeclaredNow(String host) async {
    final done = await _tokens.run(host, () async {
      final step = _hostTokenStep(host);
      final given = await step.handOnDeclared(onStep: (each) => _declaredHandOn.report(host, each));
      final why = step.problem;
      switch (given) {
        case DeclaredGiving.given:
          return const HandOn(HandOnOutcome.handedOn);
        case DeclaredGiving.notDeclared:
          return const HandOn(HandOnOutcome.notDeclared);
        case DeclaredGiving.refused when why == noTokenWaitedWords(host):
          return const HandOn(HandOnOutcome.nothingWaits);
        case DeclaredGiving.refused:
          windowLog.warn('The token declared on this computer was not handed on to $host: $why');
          return HandOn(HandOnOutcome.refused, words: why);
        case DeclaredGiving.notRun:
          if (why != null) {
            windowLog.info('The token declared on this computer could not be handed on to $host yet: $why');
          }
          return HandOn(HandOnOutcome.notRun, words: why);
      }
    });
    // A press gives to the same host now: that is no answer, the wait is handed on once it ended.
    return done ?? HandOn(HandOnOutcome.notRun, words: _tokens.busy(host));
  }

  /// Hands the declared token on by itself to each host this person administers that is heard waiting for it for a
  /// project, once per wait; a wait answered before is left to its rows until the host reports the project taken.
  void _handOnDeclaredTokens() {
    final view = _organization?.view;
    if (!mounted || view == null || !view.holdsRoles || _hostConnections == null) return;
    for (final machine in widget.machines.all) {
      final card = machine.hostCard;
      if (card == null) continue;
      final host = view.hosts.where((each) => each.name == card.name).firstOrNull;
      if (host == null || !host.admins.contains(view.me)) continue;
      final heard = _heardFrom(machine);
      if (heard == null) continue;
      final waiting = {
        for (final project in heard.projects)
          if (_hostConnections.asksForToken(card.name, project)) project.project,
      };
      // A project the host took is a new wait once it waits again; one passing through another state is not.
      _declaredHandOn.taken(card.name, {
        for (final project in heard.projects)
          if (project.state == 'carried') project.project,
      });
      if (waiting.isEmpty) continue;
      unawaited(_declaredHandOn.forWaits(card.name, waiting));
    }
  }

  /// Asks each connected machine its Machine Admin may ask how far it has come, once, and shows what it said.
  void _askHostsOnce() {
    final view = _organization?.view;
    if (view != null) _hostConnections?.askOnce(view);
    if (mounted) setState(() {});
  }

  /// What [machine] said last, where an organization's card names it; null for one no card names.
  HostProgress? _heardFrom(Machine machine) => switch (machine.hostCard) {
    // The open machine's own list counts for its own page, whatever login its card names the host under.
    final card? when _organization != null => _asListedNow(machine, _hostConnections?.heard(card.name)),
    _ => null,
  };

  /// What the Porelo of the machine [host] names, as this person's card has it, lists of its projects and when; null
  /// where that machine is not watched or not read yet.
  ///
  /// The machine is the one whose card is the organization's machine as the connection knows it, by address, port and
  /// host key; where several cards are, or none, nothing is read into what the machine said.
  ({List<Project> projects, DateTime at})? _listedOn(String host) {
    final me = _organization?.view?.me;
    final connections = _hostConnections;
    final machine = cardMachineOf(
      widget.machines.all,
      host,
      login: me,
      isTheMachine: (card) =>
          connections?.isTheMachine(host, address: card.address, port: card.sshPort, hostKey: card.hostKey) ?? true,
    );
    final fleet = machine == null ? null : widget.machines.watching(machine);
    final at = fleet?.projectsReadAt;
    return fleet == null || at == null ? null : (projects: fleet.listedProjects, at: at);
  }

  /// [said], what [machine] said as root when it was asked, with what its own Porelo lists now in place of a word on a
  /// project that Porelo, read since, says otherwise: the root answer is kept until the connection comes back or a
  /// refresh, and a wait for the token in it would outlive the token taken since.
  HostProgress? _asListedNow(Machine machine, HostProgress? said) {
    final fleet = widget.machines.all.contains(machine) ? widget.machines.watching(machine) : null;
    final listedAt = fleet?.projectsReadAt;
    return fleet == null || listedAt == null ? said : said?.asListedBy(fleet.listedProjects, listedAt: listedAt);
  }

  /// What [machine], an organization's card names, waits for before it takes [project], as it said last; null where
  /// it waits for nothing of this person's, or was not asked.
  HostProjectProgress? _waitOn(Machine machine, String project) {
    if (!_onTheOrganizationsPage(machine)) return null;
    final said = _heardFrom(machine)?.of(project);
    return said != null && (said.waitsForToken || said.hasNoAddress) ? said : null;
  }

  /// [_waitOn] in words beside the project, or null; while the declared token is handed on by itself, that.
  String? _waitWords(Machine machine, String project) {
    final wait = _waitOn(machine, project);
    final forge = organizationForgeName(_organization?.view);
    if (wait != null && wait.waitsForToken && _declaredHandOn.running(machine.hostCard!.name)) {
      return "handing your $forge token on from this computer's Porelo-Vault";
    }
    if (wait == null) return null;
    return heardWaitingWords(_hostConnections, machine.hostCard!.name, wait, forge);
  }

  /// Why work cannot start in [project] on [machine] while it waits, or null: none where the machine has taken some
  /// of it, whose rows each say whether work starts in them.
  String? _waitWhyNot(Machine machine, String project) =>
      _onTheOrganizationsPage(machine) && _takesNoWork(machine, project)
      ? waitsWhyNot(host: machine.hostCard!.name, project: project, waits: _waitWords(machine, project))
      : null;

  /// Whether [project] waits on [machine] with nothing of it taken there, so no work starts in it at all.
  bool _takesNoWork(Machine machine, String project) => _waitOn(machine, project)?.taken.isEmpty ?? false;

  /// *Give it my … token…* for [project] on [machine], where it waits for the token; offered to its Machine Admin.
  Command? _giveTokenFor(Machine machine, String project) {
    final said = _waitOn(machine, project);
    final host = machine.hostCard?.name;
    if (said == null || host == null || !(_hostConnections?.asksForToken(host, said) ?? said.waitsForToken)) {
      return null;
    }
    final view = _organization?.view;
    final card = view?.hosts.where((each) => each.name == host).firstOrNull;
    return giveTokenCommand(
      host: host,
      project: project,
      forge: organizationForgeName(view),
      give: (host) => unawaited(_giveHostToken(host)),
      busy: () => _tokens.busy(host),
      hidden: view == null || card == null || !view.holdsRoles || !card.admins.contains(view.me),
    );
  }

  /// The row's *Give it your token…*: the token's own page, every source with what it answered. [atOnce] gives the
  /// entry this computer's Porelo-Vault declares without the page, where it declares one.
  Future<String?> _giveHostTokenNow(String host, {bool atOnce = false}) async {
    final forge = organizationForgeName(_organization?.view);
    return TokenHandOns().giveHostToken(
      _hostTokenStep(host),
      atOnce: atOnce,
      stillHere: () => mounted,
      show: (step) => showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          key: const Key('organization.tokenPage'),
          title: Text('Give $host your $forge token, once'),
          content: SizedBox(
            width: Sizes.dialog,
            child: SingleChildScrollView(
              child: ListenableBuilder(
                listenable: step,
                builder: (context, _) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  spacing: Space.normal,
                  children: [
                    HostTokenPanel(
                      step: step,
                      onSignIn: () {
                        Navigator.of(context).pop();
                        _showTheForges();
                      },
                      onUnlock: () async {
                        await _unlockMachine(Machine.local());
                        if (!mounted || !context.mounted) return;
                        await step.ask(stillHere: () => mounted && context.mounted);
                      },
                    ),
                    if (step.giving || step.hearing)
                      Text(
                        'Close leaves the hand-over running; once it ends, $host\'s row says whether it still waits for '
                        'its token.',
                        key: const Key('organization.tokenPage.runsOn'),
                      ),
                  ],
                ),
              ),
            ),
          ),
          actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Close'))],
        ),
      ),
    );
  }

  /// Gives [host] the token [answer] found: the declared one handed on by Porelo, the kept one fed over ssh, or the
  /// secrets file's in a terminal. Answers null once the host took it, or why not.
  Future<String?> _giveTokenFrom(String host, TokenSourceAnswer answer) async {
    final view = _organization?.view;
    final forge = organizationForgeName(view);
    final address = organizationKeptTokenAddress(view);
    final where = forge == 'central forge' ? 'the central forge' : forge;
    final machine = widget.machines.all.where((machine) => machine.hostCard?.name == host).firstOrNull;
    final card = machine?.hostCard;
    if (machine == null || card == null) return 'Connect to $host first.';
    try {
      switch (answer) {
        case TokenSourceAnswer(source: TokenSource.declared, :final declared?):
          try {
            return handedOverWords(host, declared, handedOver: await _organization!.source.handTokenTo(host));
          } on OrganizationRefused catch (refused) {
            // The host takes a token only while a project of it waits for one.
            if (refused.exitCode == noTokenWaitedExit) return noTokenWaitedWords(host);
            return '$host was given no token: ${refused.words}';
          }
        case TokenSourceAnswer(source: TokenSource.kept) when address != null:
          final command = organizationRefreshArguments(
            card: card,
            config: machine.sshConfig,
            environment: widget.machines.tunnels.configEnvironment ?? desk.environment,
            windows: desk.isWindows,
          );
          return tokenGivenWords(host, forge, await _forges.feedKeptToken(address, command));
        case TokenSourceAnswer(source: TokenSource.secretsFile, :final secrets?):
          return await _feedSecrets(host, forge, where, machine, card, secrets);
        default:
          return noTokenWords(host, forge);
      }
    } on HostFilesRefused catch (refused) {
      return refused.message;
    } on FormatException catch (refused) {
      return refused.message;
    } on WorkspaceRefused catch (refused) {
      return refused.words;
    } on ForgeRefused catch (refused) {
      return refused.words;
    } on ProcessException catch (failed) {
      return 'This computer could not run ssh, so $host was given no token: ${failed.message}';
    }
  }

  Future<String?> _feedSecrets(
    String host,
    String forge,
    String where,
    Machine machine,
    HostCardSsh card,
    CentralToken secrets,
  ) async {
    final command = organizationRefreshFeedCommand(
      card: card,
      config: machine.sshConfig,
      token: secrets,
      environment: widget.machines.tunnels.configEnvironment ?? desk.environment,
      windows: desk.isWindows,
    );
    if (!mounted) return null;
    String? lastSaid;
    final end = await runInATerminal(
      context,
      lastLine: (line) => lastSaid = line,
      title: 'Give $host your $forge token, once',
      explanation:
          '$host has no account at $where. For setup it uses your $forge token once to add read-only keys '
          "to the Porelo organization's repository and any waiting projects' central repositories, and to copy those "
          'projects to its own forge. From then on it reads with those keys. It does not keep the token. '
          'The token must be allowed to administer those repositories (Administration: write) and read their contents. '
          '${_centralTokenWords(secrets, host)}',
      machine: machine,
      command: command,
      open: widget.sessions.openTerminal,
      showCommand: false,
      completed: '$host took the token.',
      answersForTheWindow: true,
    );
    if (end.started && end.code == 0) return null;
    if (!end.started) return '$host was given no token: its terminal could not be opened.';
    final last = lastSaid?.trim() ?? '';
    return '$host did not take the token: ${last.isEmpty ? 'its terminal ended with code ${end.code}' : last}';
  }

  /// What a terminal feeding the central token to [target] will ask of the person.
  String _centralTokenWords(CentralToken token, String target) => token is SecretsFile
      ? 'Type the master password of your secrets file into the terminal. The terminal reads the central forge token '
            'from that file and sends it to $target on its standard input; this window does not see or keep it.'
      : 'The terminal sends the central forge token this instance was started with to $target on its standard input, '
            'and asks nothing.';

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
  }) {
    final watched = widget.machines.all.contains(machine);
    progress = _asListedNow(machine, progress);
    // The menu and the page's own button name what the same word of the host says is ahead.
    if (watched && progress != null) {
      final answering = widget.machines.watching(machine)?.reachability == Reachability.connected;
      final central = {
        for (final each in _centralCommands(machine, project, answering: answering, heard: progress)) each.id: each,
      };
      commands = [for (final each in commands) central[each.id] ?? each];
    }
    // What the machine waits for, as it said last: on this page however it was opened, never read as carried.
    final waitOn = _waitOn(machine, project.name) ?? progress?.of(project.name);
    final waits = heardWaitingWords(
      _hostConnections,
      machine.hostCard?.name ?? '',
      waitOn,
      organizationForgeName(_organization?.view),
    );
    // Where the machine has taken some of it, each repository's row says whether work starts there.
    final waitWhyNot = waits == null || (waitOn?.taken.isNotEmpty ?? false)
        ? null
        : waitsWhyNot(host: machine.hostCard!.name, project: project.name, waits: waits);
    return ProjectDetailsPage(
      key: ValueKey('project ${machine.name}/${project.name}'),
      settings: widget.settings,
      explanation: pageWords['project']!,
      machine: machine,
      machineState: !watched
          ? 'not read'
          : widget.machines.watching(machine)?.reachability == Reachability.connected
          ? 'Connected'
          : widget.machines.watching(machine)?.answered ?? false
          ? 'Not connected'
          : 'not read',
      project: project,
      commands: commands,
      onBack: () => widget.shell.goTo(Section.projects),
      onMachine: () => _openPageMachine(machine),
      machinePath: from == null
          ? null
          : [
              ..._machineSectionPath(machine),
              if (from.machineSection case final section?)
                (label: section.label, go: () => _chooseTreePlace(from, false)),
            ],
      onGeneralPage: from == null ? null : () => _openGeneralProject(project.name),
      machineNote: from == null || !_onTheOrganizationsPage(machine) ? null : notRead,
      highlight: highlight,
      onShown: widget.shell.shown,
      details: ProjectHeader(
        project: project,
        muted: widget.notifications.muted.contains(project.name),
        menu: commands,
        showTitle: false,
        onSync: (repository) {
          _openPageProject(machine, project.name);
          unawaited(_syncTheUpstream(repository: repository));
        },
        onBackups: (repository) {
          _openPageProject(machine, project.name);
          unawaited(_showTheBackups(repository: repository));
        },
        onOpens: (repository) {
          _openPageProject(machine, project.name);
          _checkWorkCanStart(repository: repository);
        },
        onReach: (repository) {
          _openPageProject(machine, project.name);
          unawaited(_openEgress(repository: repository));
        },
        onStart: (repository) {
          _openPageProject(machine, project.name);
          unawaited(_startWork(repository: repository));
        },
        homeserver: _homeserverWords(machine, project.name),
        onTheMachine: from == null && waits == null
            ? null
            : _onTheMachine(
                machine,
                project,
                progress: progress ?? _heardFrom(machine),
                read: notRead == null || waits != null,
              ),
        waits: waits == null ? null : 'The machine $waits',
        waitsWhy: switch (_organization?.view) {
          final view?
              when waitOn != null &&
                  (_hostConnections?.asksForToken(machine.hostCard?.name ?? '', waitOn) ?? waitOn.waitsForToken) =>
            organizationTokenWords(view, machine.hostCard!.name, project: project.name),
          _ => null,
        },
        giveToken: _giveTokenFor(machine, project.name),
        bringToCentral: commands.where((each) => each.id == 'project.bringToCentral').firstOrNull,
        centralSaid: _centralReleases.said(machine.name, project.name),
        storeCentralToken: commands.where((each) => each.id == 'project.storeCentralToken').firstOrNull,
        inDefault: project.name == defaultProject && watched ? _inDefaultOn(machine) : null,
        onTakeOut: project.name == defaultProject && watched
            ? (repository) => unawaited(_takeOutOfDefault(machine, repository))
            : null,
        takeOutUnavailable: !watched
            ? 'This machine is not connected.'
            : _takingOutOfDefault.contains(machine.name)
            ? 'A repository is being taken out of default now.'
            : notAnswering(widget.machines.watching(machine)),
        startUnavailable: !watched
            ? 'This machine is not connected.'
            : waitWhyNot ?? StartWork.whyNot(project.project) ?? notAnswering(widget.machines.watching(machine)),
      ),
      jobs: [
        for (final job in widget.templates.forProject(project.name))
          (
            words: '${job.name} ${job.agent} ${job.mode.name}',
            child: TemplateRow(
              job: job,
              highlighted: highlight == 'template.start/${job.project}/${job.name}',
              onShown: widget.shell.shown,
              unavailable: watched && job.startable
                  ? waitWhyNot ?? notAnswering(widget.machines.watching(machine))
                  : 'This job cannot start here.',
              onPressed: () {
                _openPageProject(machine, project.name);
                unawaited(_startFromTemplate(job));
              },
            ),
          ),
      ],
    );
  }

  /// The project's own page, for all of it: the organization's where it lists the project, else its page under My
  /// projects.
  void _openGeneralProject(String project) {
    final organization = _organization?.view;
    if (organization != null && organization.projects.any((each) => each.name == project)) {
      _chooseTreePlace(const ShellPlace(Section.projects), false);
      setState(() {
        _organizationProjectFrom = const ShellPlace(Section.projects);
        _organizationProject = project;
      });
      return;
    }
    _projectFrom = null;
    setState(() {});
  }

  /// What [machine] holds of each repository of [project], by name: from what the host said where its card names it,
  /// and from the machine's own list of work.
  Map<String, OnTheMachine> _onTheMachine(
    Machine machine,
    ProjectOnScreen project, {
    required HostProgress? progress,
    required bool read,
  }) {
    final fleet = widget.machines.all.contains(machine) ? widget.machines.watching(machine) : null;
    // A machine that does not answer now has its last list, which is no word on what runs there now.
    final tasks = fleet != null && fleet.listRead && fleet.reachability == Reachability.connected ? fleet.tasks : null;
    final p = project.project;
    final listed = <String, Repository>{
      for (final each in workRepositoriesOf(project.name, p.repositoryStates)) each.name: each,
    };
    final names = listed.keys.toSet();
    if (!_onTheOrganizationsPage(machine)) {
      return {
        for (final each in listed.values)
          each.name: (
            words: repositoryOnAMachine(project: project.name, listed: each, carried: p.carried, tasks: tasks),
            carried: each.carriedHere,
            startRefused: null,
            central: centralOnAMachine(each),
          ),
      };
    }
    final card = machine.hostCard!.name;
    final host = _organization?.view?.hosts.where((each) => each.name == card).firstOrNull;
    final carriedAlone = host?.repositories[project.name];
    final said = progress?.of(project.name);
    final forge = organizationForgeName(_organization?.view);
    // The same answer the page's head takes: a wait the token handed on answers is being taken.
    final taking = said != null && said.waitsForToken && !(_hostConnections?.asksForToken(card, said) ?? true);
    return {
      for (final name in {
        ...names,
        for (final row in said?.repositories ?? const <HostRepositoryProgress>[]) row.repository,
        ...?carriedAlone,
      }.where((each) => isAWorkRepository(project.name, each)))
        name: (
          words: repositoryOnTheMachine(
            project: project.name,
            repository: name,
            progress: said,
            progressRead: read && progress != null,
            tasks: tasks,
            carriedAlone: carriedAlone,
            listed: listed[name],
            forge: forge,
            taking: taking,
          ),
          carried: carriedOnTheMachine(
            repository: name,
            progress: said,
            progressRead: read && progress != null,
            carriedAlone: carriedAlone,
            listed: listed[name],
            forge: forge,
            taking: taking,
          ),
          startRefused: startRefusedOnTheMachine(
            repository: name,
            progress: said,
            progressRead: read && progress != null,
            carriedAlone: carriedAlone,
            listed: listed[name],
            forge: forge,
            taking: taking,
          ),
          central: centralOnTheMachine(
            repository: name,
            progress: said,
            progressRead: read && progress != null,
            listed: listed[name],
          ),
        ),
    };
  }

  Widget _machineBody(Machine selected, FleetModel? fleet, String? highlight) {
    final machine = widget.shell.itemMachine ?? selected;
    final watched = widget.machines.all.contains(machine);
    final projectName = widget.shell.itemProject ?? fleet?.selectedProject?.name;
    final project = projectsOnMachine(
      widget.machines,
      machine,
    ).where((project) => project.name == projectName).firstOrNull;
    // A project's page whose project went - removed, cleared - goes back to the
    // list of projects rather than showing its machine's page under the project's name (walk 9).
    if (widget.shell.section == Section.project && project == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            widget.shell.section == Section.project &&
            (widget.shell.itemProject ?? _fleet?.selectedProject?.name) == projectName) {
          widget.shell.goTo(Section.projects);
        }
      });
    }
    if (widget.shell.section == Section.project && project != null) {
      final commands = _pageProjectCommands(machine, project);
      final from = identical(_projectOpenedAt, widget.shell.place) && _projectFrom?.machine?.name == machine.name
          ? _projectFrom
          : null;
      if (from != null && _onTheOrganizationsPage(machine)) {
        return HostProgressReading(
          key: ValueKey('project-on-machine ${machine.name}/${project.name}'),
          organization: _organization!,
          connections: _hostConnections,
          host: machine.hostCard!.name,
          builder: (context, progress, why) =>
              _projectPage(machine, project, commands, highlight, from: from, progress: progress, notRead: why),
        );
      }
      return _projectPage(machine, project, commands, highlight, from: from);
    }
    final own = widget.machines.watching(machine);
    if (own != null) _keepTheVaultButtonTrue(machine, own);
    final onePage = machine.hostCard != null && _organization != null;
    final details = MachineDetailsPage(
      key: ValueKey('machine ${machine.name}'),
      embedded: onePage,
      machine: machine,
      machines: widget.machines,
      commands: watched
          ? [
              // Stopping everything first: dangerous entries go last in the order they come, so it leads clearing
              // and forgetting there.
              for (final command in [
                ..._commands().where((command) => command.id == 'machine.panic'),
                ..._machineMenu(on: machine),
              ])
                command.unless(_itemScopeProblem(command)),
            ]
          : const [],
      highlight: highlight,
      onShown: widget.shell.shown,
      onBack: () => widget.shell.goTo(Section.machines),
      onProject: (project) => _openPageProject(machine, project, from: ShellPlace(Section.machine, machine: machine)),
      projectCommands: (project) => _pageProjectCommands(machine, project),
      tools: own != null ? _vaultButtonsFor(machine, own, _toolsFor(machine).vault) : null,
    );
    return onePage
        ? _machineOnePage(
            machine.hostCard!.name,
            work: details,
            machineProjects: machineProjectRows(
              machine: machine,
              machines: widget.machines,
              onProject: (project) =>
                  _openPageProject(machine, project, from: ShellPlace(Section.machine, machine: machine)),
              projectCommands: (project) => _pageProjectCommands(machine, project),
              waits: (project) => _waitWords(machine, project.name),
            ),
          )
        : details;
  }

  /// One server's one page, reached from either list: where a person stands, what they do there, and its managing.
  /// Opens *Set up a machine* through the one guard every way to it shares, so quick clicks open one wizard.
  Future<void> _prepareOnce({String? machineName, HostPreparation? startingOver}) async {
    final access = _hostRuns.hostAccess;
    Future<void> open() => _openPrepare(machineName: machineName, startingOver: startingOver);
    return access == null ? open() : access.prepare(open);
  }

  /// Opens *Set up a machine*, with the check where the collection carried here holds one; [startingOver] opens it at
  /// the key of that run, which is let go only once a new one starts.
  Future<void> _openPrepare({String? machineName, HostPreparation? startingOver}) async {
    final carried = await HostCheckRun().carried();
    if (!mounted) return;
    final keys = SshHostKeys();
    final setup = ServerSetup(
      access: _hostRuns.hostAccess,
      runs: _hostRuns,
      settings: widget.settings,
      hostCheck: carried.run,
      noCheckWhy: carried.why,
      knownWithAnother: keys.knownWithAnother,
      forgetOldKey: keys.forget,
      // The card key is in the agent, never in a file here: ssh is told to offer that key alone.
      rootLogin: ({required address, required pin, required cardKey}) => tryRootLogin(
        OpenSsh(
          knownHosts: File(pin),
          identity: '',
          agentOnly: true,
          agentPublicKey: cardKey,
          deadline: machineWait(const Duration(seconds: 30)),
        ),
        address,
      ),
      machineName: machineName,
      startingOver: startingOver,
    );
    try {
      await showServerSetupWizard(
        context,
        setup: setup,
        openTerminal: _openServerTerminal,
        token: _hostTokenStep,
        onSignIn: _showTheForges,
        onUnlock: () => unawaited(_unlockMachine(Machine.local())),
      );
    } finally {
      setup.dispose();
    }
  }

  /// The provider's first login, in a terminal on this computer: the person types there, the window never does.
  Future<void> _openServerTerminal(BuildContext context, List<String> command) async {
    await runInATerminal(
      context,
      title: 'A terminal on the server',
      explanation:
          'This logs in with the account your provider gave you, trusting only the SSH host key you compared. Paste '
          'the line there, and close the terminal once it is done.',
      machine: Machine.local(),
      command: command,
      open: widget.sessions.openTerminal,
    );
  }

  /// Prepares the machine named, where this computer offers preparing at all.
  void Function(String)? get _prepareThisMachine =>
      _commands().any((command) => command.id == 'host.prepare' && command.visible)
      ? (host) => unawaited(_prepareOnce(machineName: host))
      : null;

  /// The preparation running on this computer for the organization's machine [host], as *My machines* lists it.
  HostPreparation? _preparingFor(String host) =>
      _hostRuns.preparing.where((run) => run.record.hostName == host).firstOrNull;

  ShellPlace _organizationDetailOrigin(ShellPlace? from, ShellPlace fallback) {
    if (from == null) return fallback;
    // An organization removed or replaced since opening cannot remain an ancestor.
    if (from.section == Section.organization && from.organization != _organization?.view?.name) return fallback;
    return from;
  }

  List<LeafPathStep> _organizationDetailPath(ShellPlace? from, ShellPlace fallback, VoidCallback back) {
    final origin = _organizationDetailOrigin(from, fallback);
    if (origin.section != Section.organization) return [(label: origin.section.label, go: back)];
    return [
      (label: 'Organizations', go: () => _chooseTreePlace(const ShellPlace(Section.organizations), true)),
      (
        label: origin.organization ?? 'Organization',
        go: () => _chooseTreePlace(ShellPlace(Section.organization, organization: origin.organization), true),
      ),
      if (origin.organizationSection case final section?) (label: section.label, go: back),
    ];
  }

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
  }) {
    final machine = widget.machines.all.where((machine) => machine.hostCard?.name == host).firstOrNull;
    return ListenableBuilder(
      // Read again as a preparation starts and ends, so the page offers its protocol, not a second start; and as the
      // machine answers, for its head.
      listenable: Listenable.merge([_hostRuns, if (machine != null) ?widget.machines.watching(machine)]),
      builder: (context, _) => OrganizationHostPage(
        onlyAdmins: onlyAdmins,
        settings: explanationId == null ? null : widget.settings,
        explanationId: explanationId,
        explanation: explanationId == null ? const [] : explanation ?? pageWords[explanationId]!,
        version: machine == null ? null : widget.machines.watching(machine)?.info?.version,
        lastAnswered: machine == null ? null : widget.machines.watching(machine)?.lastAnswered,
        path:
            path ??
            _organizationDetailPath(
              _organizationHostFrom,
              const ShellPlace(Section.machines),
              _backFromOrganizationHost,
            ),
        onPrepare: _prepareThisMachine,
        preparing: _preparingFor,
        onProtocol: (run) => unawaited(_openHostRun(run)),
        key: ValueKey(host),
        organization: _organization!,
        connections: _hostConnections,
        onGiveToken: _giveHostToken,
        onStartWork: (host, project) async {
          final machine = widget.machines.all.where((machine) => machine.hostCard?.name == host).firstOrNull;
          if (machine == null) return 'This window does not have $host among its machines, so it cannot start there.';
          widget.machines.select(machine);
          if (project == null) {
            final fleet = _fleet;
            if (fleet == null) {
              return '$host is not answering yet, as it is being opened, so no work can start there now.';
            }
            // The organization's view may be older than what the machine lists: Default is not taken unasked.
            await fleet.refresh(quietly: true);
            if (!mounted) return null;
            final others = fleet.projects.where(
              (each) =>
                  each.name != defaultProject &&
                  (each.canBeActedOn || each.project.carried) &&
                  !_takesNoWork(machine, each.name),
            );
            if (others.isNotEmpty) {
              unawaited(_newWork(on: machine));
              return null;
            }
            // Its output and its session are shown under Work, and not on this page.
            widget.shell.goTo(Section.work);
            unawaited(_startInDefault());
            return null;
          }
          return _startFromTheMachinePage(host, project);
        },
        keys: _keys,
        refresh: _organizationPageRefresh,
        host: host,
        work: work,
        machineProjects: machineProjects,
        onBack: _backFromOrganizationHost,
      ),
    );
  }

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
    final view? => _explainedHead(openedPageId(widget.shell.opened), view),
    null => null,
  };

  /// The page opened over the frame, without its explanation.
  Widget? _openedView({Machine? on}) {
    final opened = widget.shell.opened;
    if (opened is NothingOpened) return null;
    final machine = on ?? widget.machines.current;
    if (!widget.machines.all.contains(machine) &&
        opened is! OperationsOpened &&
        opened is! OperationOpened &&
        opened is! LogOpened) {
      return null;
    }
    late final fleet = widget.machines.watching(machine);
    switch (opened) {
      case NothingOpened():
        return null;
      case WorkOpened():
        final task = fleet?.selectedTask;
        if (fleet == null || task == null) return null;
        return WorkDetail(
          task: task,
          repository: fleet.projectOf(task)?.repositoryOf(task),
          held: widget.held,
          handing: _handing,
          handIns: _handIns,
          machine: machine.name,
          role: widget.settings.plannedOffer(machine.name, task.name)?.role,
          backend: fleet.backend,
          blockTasks: _blockTasks,
          onStoreTheBuildsCredential: reachesTheHostItself(machine)
              ? (missing) => _storeOnTheHost(machine, missing)
              : null,
          onClose: widget.shell.close,
        );
      case BackupsOpened():
        return BackupsView(
          backups: widget.backups,
          onConsider: (backup) =>
              fleet == null ? _notWatchedYet(machine) : unawaited(widget.backups.consider(fleet.backend, backup)),
          onConsiderRestoring: (backup) => fleet == null
              ? _notWatchedYet(machine)
              : unawaited(widget.backups.considerRestoring(fleet.backend, backup)),
          onRestore: ({required force}) => _restoreTheMirror(force: force, on: machine),
          onRemove: () => _removeTheBackup(on: machine),
          onLetItBe: widget.backups.letItBe,
          onClose: widget.shell.close,
        );
      case EgressOpened():
        return EgressView(egress: widget.egress, onClose: widget.shell.close);
      case GateOpened():
        return GateView(
          gate: widget.gate,
          focusNode: _openedFocus,
          onOpen: (push) => unawaited(_look(push, on: machine)),
          onClose: widget.shell.close,
        );
      case ReviewOpened():
        final machine = widget.machines.current;
        final login = machine.needsATunnel ? machine.host : null;
        final sshConfig = reviewFetchConfig(machine, windows: desk.isWindows);
        return ReviewView(
          gate: widget.gate,
          onBack: widget.shell.openGate,
          onClose: widget.shell.close,
          onApprove: () => unawaited(_approve(on: machine)),
          onReject: () => unawaited(_reject(on: machine)),
          login: login,
          sshConfig: sshConfig,
          onFetchHere: (push) => _fetchHere(push, on: machine, login: login),
          machine: machine.name,
          onRefreshKeys: () => fleet == null ? _notWatchedYet(machine) : unawaited(widget.gate.readKeys(fleet.backend)),
          onTryKey: (key) =>
              fleet == null ? _notWatchedYet(machine) : unawaited(widget.gate.tryKey(fleet.backend, key)),
          onKeepKey: (key) => unawaited(_keepKey(key, on: machine)),
          onWithoutLineEndings: (without) => fleet == null
              ? _notWatchedYet(machine)
              : unawaited(widget.gate.showWithoutLineEndings(fleet.backend, without)),
          onReadMoreDiff: () =>
              fleet == null ? _notWatchedYet(machine) : unawaited(widget.gate.readMoreDiff(fleet.backend)),
          // Offered only where a terminal opens on the machine from here.
          onKeyTerminal: onTheMachine(machine, const <String>['porelo'], terminal: true) == null
              ? null
              : () => unawaited(_refusedKeyInATerminal(on: machine)),
          onTry: onTheMachine(machine, const <String>['porelo'], terminal: true) == null
              ? null
              : () => unawaited(_tryThePush(on: machine)),
          onOpenTrial: onTheMachine(machine, const <String>['porelo'], terminal: true) == null
              ? null
              : () => unawaited(_openTheTrial(on: machine)),
          onEndTrial: () => unawaited(_endTheTrial(on: machine)),
        );
      case LogOpened(:final task, :final log, :final formatted):
        final tail = widget.logs.find(task, log, formatted: formatted);
        if (tail == null) return null;
        return LogView(tail: tail, logs: widget.logs, onClose: widget.shell.close);
      case OperationsOpened():
        return OperationsList(
          operations: widget.operations,
          machine: machine.name,
          focusNode: _openedFocus,
          onOpen: widget.shell.openOperation,
          onClose: widget.shell.close,
        );
      case OperationOpened(:final id):
        final operation = widget.operations.byId(id);
        if (operation == null) return null;
        // Open is seen, wherever it was opened from and whether it failed before or while it was.
        // Not now: this runs while the frame is drawn, and seeing it redraws the frame.
        if (operation.failed && !operation.seen) {
          scheduleMicrotask(() => widget.operations.see(operation));
        }
        return OperationOutputView(
          key: ValueKey(operation.id),
          operation: operation,
          run: _runs[id],
          restart: _runs[id] == null ? null : _restartCommand(_runs[id]!),
          signIn: _signInsAfterAFailedStart[id] == null
              ? null
              : SignInPanel(signingIn: _signInsAfterAFailedStart[id]!, keyed: 'operation'),
          onBack: widget.shell.openOperations,
          onClose: widget.shell.close,
        );
    }
  }

  /// Opens the terminal of the task started *With you* that its order marks to open one, on the machine it runs on:
  /// as a session opens anywhere else in the window. An order that marks none opens none.
  Future<void> _storyWorkStarted(
    PlanningSource source,
    String project,
    String story,
    List<(PlanningTaskOrder, PlanningTaskStarted)> tasks,
  ) async {
    // Only a task a person works with has a terminal to open, whatever an order marks.
    final (order, started) =
        tasks.where((each) => each.$1.mode == Mode.agent.name && each.$1.opensTerminal).firstOrNull ?? (null, null);
    if (order == null || started == null || !mounted) return;
    final machine = widget.planning?.startedOn(project, started.container);
    if (machine == null || !widget.machines.all.contains(machine)) return;
    final listed = widget.machines.watching(machine)?.tasks;
    if (listed == null) return;
    // Until the machine's list shows it, the task as Start answered it: the container is its name everywhere.
    final task =
        listed.where((each) => each.name == started.container).firstOrNull ??
        Task.from({
          'name': started.container,
          'task': started.task,
          'project': project,
          'repository': order.repository,
          'agent': order.agent,
          'model': order.model,
          'mode': order.mode,
          'running': true,
        });
    _workView.rememberStarted(machine.name, [task], observed: listed);
    _workView.showNewTerminal(machine.name, task);
    _openSession(task, on: machine);
  }

  /// Stops the tasks of a stopped run on the machines they were started on, reporting the end of each one stopped.
  Future<void> _storyWorkStopped(
    PlanningSource source,
    String project,
    String story,
    List<PlanningTaskStarted> tasks,
  ) async => widget.planning?.reports?.stop(source, project, story, tasks);

  /// A refused report of a planned task, or a refused follow-up start: on its project's board where the window shows
  /// one, else where the window says what a machine answered.
  void _planningReportProblem(String? provider, String? project, Object error) {
    if (!mounted) return;
    if (_planning?.at(provider, project) case final board?) {
      board.reportActionProblem(error);
    } else {
      _say(planningFailureWords(error));
    }
  }

  /// Opens a session on [task] in its tab under *Running*, the one place a terminal is, leaving the one
  /// that was open: **one at a time**.
  void _openSession(Task task, {Machine? on}) {
    _workView.showTab(
      WorkView.placeOf((on ?? widget.machines.current).name, task.name),
      byHand: task.mode == Mode.unattended,
    );
    widget.shell.goTo(Section.work);
    widget.shell.close();
  }

  @override
  void dispose() {
    _optionsFocus.dispose();
    _firstChoiceFocus.dispose();
    _stopReadingOnceWatched();
    if (widget.planning?.reports case final reports?) {
      reports.onProblem = null;
      reports.onFollowUps = null;
    }
    widget.planning?.starts
      ?..chooseDiscussion = null
      ..onDiscussionStarted = null
      ..onSignInNeeded = null
      ..operations = null
      ..openOperation = null;
    _attention
      ..removeListener(_storeMissingForgeTokens)
      ..dispose();
    _stopPanelNotices?.call();
    _blockTasks?.dispose();
    _blockPanels?.dispose();
    _needsYouLead.dispose();
    _signInsNeeded.dispose();
    _forgeTokens.dispose();
    _planning?.dispose();
    widget.machines.pauseAutomaticRetries();
    widget.shell.removeListener(_followTreeTool);
    widget.shell.beforeNavigation = null;
    _blockRowsChanged?.removeListener(_openBlockRows);
    widget.blocks?.frame = null;
    widget.shell.blockAbove = null;
    widget.shell.removeListener(_checkOrganizationPlace);
    _organization?.removeListener(_checkOrganizationPlace);
    widget.machines.removeListener(_machineChanged);
    widget.machines.removeListener(_forgeRecords.look);
    _forges.removeListener(_forgeRecords.look);
    _forgeRecords.dispose();
    if (widget.planning?.client case final Listenable planner) {
      planner.removeListener(_plannersLogChanged);
      planner.removeListener(_plannerStartChanged);
    }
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
    final source = widget.organizationSource;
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
    if (widget.hostConnections == null) _hostConnections?.dispose();
    _organization?.dispose();
    _centralReleases.removeListener(_homeserversChanged);
    _centralReleases.dispose();
    for (final run in _runs.values) {
      run.dispose();
    }
    for (final signIn in _signInsAfterAFailedStart.values) {
      signIn.dispose();
    }
    for (final check in _waitsForAFailedStart.values) {
      widget.operations.removeListener(check);
    }
    _waitsForAFailedStart.clear();
    widget.shell.removeListener(_leaveTheSignInsWithTheirView);
    widget.shell.removeListener(_moveKeyboard);
    widget.sessions.removeListener(_moveKeyboard);
    widget.shell.removeListener(_leaveTheSessionWithItsPage);
    _workView.removeListener(_leaveTheSessionWithItsPage);
    _workView.removeListener(_moveKeyboard);
    widget.settings.removeListener(_keepRefreshing);
    _refreshing?.cancel();
    _leaving.dispose();
    _homeservers.removeListener(_homeserversChanged);
    widget.hostAccess?.removeListener(_homeserversChanged);
    _workView.dispose();
    _hostRuns.dispose();
    _homeservers.dispose();
    _openedFocus.dispose();
    _frameFocus.dispose();
    _handing.dispose();
    _handIns.dispose();
    _startingAgents.dispose();
    // Only the one made here: a connection the app handed in is the app's.
    if (widget.forges == null) _forges.dispose();
    super.dispose();
  }
}

/// Runs the command with this id, whatever key, menu or finder asked for it.
class _RunCommand extends Intent {
  const _RunCommand(this.id);

  final String id;
}

/// The user new machines run work as, checked as it is typed.
class _WorkUserDialog extends StatefulWidget {
  const _WorkUserDialog({required this.current});

  final String current;

  @override
  State<_WorkUserDialog> createState() => _WorkUserDialogState();
}

class _WorkUserDialogState extends State<_WorkUserDialog> {
  late final _name = TextEditingController(text: widget.current);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final valid = Settings.isUserName(_name.text.trim());
    return AlertDialog(
      title: const Text('New machines run work as'),
      content: SizedBox(
        width: Sizes.dialogNarrow,
        child: TextField(
          key: const Key('work-user'),
          controller: _name,
          autofocus: true,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: 'User',
            helperText:
                "Created on a new machine by Porelo's setup script. Machines already set up "
                'keep theirs.',
            errorText: valid ? null : 'Lower-case letters, digits, _ and -, starting with a letter',
            border: const OutlineInputBorder(),
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        FilledButton(
          key: const Key('work-user-save'),
          onPressed: valid ? () => Navigator.of(context).pop(_name.text.trim()) : null,
          child: const Text('Keep it'),
        ),
      ],
    );
  }
}

/// The forges set up on this computer, kept in its settings beside everything else it remembers.
class _ForgesInSettings implements ForgeEntries {
  _ForgesInSettings(this._settings);

  final Settings _settings;

  @override
  Future<List<Object?>> read() async => _settings.forges;

  @override
  Future<void> write(List<Map<String, Object?>> entries) => _settings.rememberForges(entries);
}

/// What is said above [agent]'s sign-in on [machine], from the flow its definition names.
///
/// A missing or unknown flow promises no way of its own: it says what every sign-in has in common and
/// where the agent documents its own.
String signInExplanation(Agent agent, String machine) {
  const stored = 'What the sign-in gives goes into the vault there, and never through this program.';
  final opening =
      'This runs the agent’s own sign-in on $machine. It shows a link: open it in your browser and sign in.';
  return switch (agent.loginFlow) {
    LoginFlow.pasteCode => '$opening Paste the code shown in your browser into the terminal below. $stored',
    LoginFlow.deviceCode => '$opening Confirm on the device page the code the terminal below shows. $stored',
    LoginFlow.loopback => '$opening The page then hands the answer back by itself. $stored',
    null =>
      '$opening Then follow what the terminal below says.'
          '${agent.loginDocumentation.isEmpty ? '' : ' The agent describes its sign-in at ${agent.loginDocumentation}.'} $stored',
  };
}

/// What the machine's use cases ask of the shell: whether it still shows a machine, its words and its terminals.
class _ShellWindow implements MachineWindow {
  _ShellWindow(this._shell);

  final _ShellState _shell;

  @override
  bool stillThere(Machine machine) => _shell.mounted && _shell.widget.machines.all.contains(machine);

  @override
  void notWatchedYet(Machine machine) => _shell._notWatchedYet(machine);

  @override
  void say(String words, Machine machine) => _shell._say(words, on: machine);

  @override
  Future<void> inATerminal(
    Machine machine, {
    required String title,
    required String explanation,
    required List<String> command,
  }) async {
    if (!_shell.mounted) return;
    await runInATerminal(
      _shell.context,
      title: title,
      explanation: explanation,
      machine: machine,
      command: command,
      open: _shell.widget.sessions.openTerminal,
    );
  }
}

/// The dialogs forgetting a machine asks through.
class _ForgetDialogs implements ForgetAsks {
  _ForgetDialogs(this._shell);

  final _ShellState _shell;

  Command _takeDownOf(Machine machine) =>
      _shell._hostCommands(machine).singleWhere((command) => command.id == 'machine.takeDown');

  @override
  Future<ForgetWarning> warn(Machine machine) async {
    final takeDown = _takeDownOf(machine);
    final decision = await showDialog<ForgetWarning>(
      context: _shell.context,
      builder: (context) => AlertDialog(
        key: const Key('host-forget-warning'),
        title: Text('Forget ${machine.name}?'),
        content: SizedBox(
          width: Sizes.dialogMedium,
          child: DialogScroll(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(MachineActions.forgetting),
                const SizedBox(height: Space.normal),
                const Text(
                  'It keeps running, and stands on under Organization. A rented one goes on billing at its provider.',
                ),
                if (takeDown.unavailable != null) Text('This action is unavailable: ${takeDown.unavailable}'),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          TextButton(
            onPressed: takeDown.available ? () => Navigator.pop(context, ForgetWarning.takeDown) : null,
            child: Text(takeDown.label),
          ),
          FilledButton(
            key: const Key('forget-it'),
            onPressed: () => Navigator.pop(context, ForgetWarning.forget),
            child: const Text('Forget it'),
          ),
        ],
      ),
    );
    return decision ?? ForgetWarning.cancel;
  }

  @override
  void takeDown(Machine machine) => _takeDownOf(machine).run();

  @override
  Future<bool> confirm(Machine machine) async {
    final yes = await showDialog<bool>(
      context: _shell.context,
      builder: (context) => AlertDialog(
        title: Text('Forget ${machine.name}?'),
        content: const SizedBox(width: Sizes.dialogMedium, child: Text(MachineActions.forgetting)),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
          FilledButton(
            key: const Key('forget-it'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Forget it'),
          ),
        ],
      ),
    );
    return yes == true;
  }

  @override
  Future<bool?> confirmWithTheEntry(Machine machine) async {
    var removeEntry = false;
    final yes = await showDialog<bool>(
      context: _shell.context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text('Forget ${machine.name}?'),
          content: SizedBox(
            width: Sizes.dialogMedium,
            child: DialogScroll(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Text(MachineActions.forgetting),
                  const SizedBox(height: Space.normal),
                  CheckboxListTile(
                    key: const Key('forget-host-entry'),
                    contentPadding: EdgeInsets.zero,
                    value: removeEntry,
                    onChanged: (value) => setState(() => removeEntry = value ?? false),
                    title: Text('Also remove Host ${machine.host} from ~/.ssh/config'),
                    subtitle: const Text('The entry setting it up wrote; the file as it was is kept.'),
                  ),
                ],
              ),
            ),
          ),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
            FilledButton(
              key: const Key('forget-it'),
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Forget it'),
            ),
          ],
        ),
      ),
    );
    return yes == true ? removeEntry : null;
  }

  @override
  void leave(Machine machine) => _shell.widget.shell.goTo(Section.machines);
}

/// What this frame does for the building blocks.
class _ShellBlockFrame implements BlockFrame {
  _ShellBlockFrame(this._shell);

  final _ShellState _shell;

  @override
  void openMachine(Machine machine) => _shell._openPageMachine(machine);

  @override
  void openTask(Machine machine, BlockTask task) {
    final shell = _shell;
    if (!shell._beforeNavigation(Section.work, () => openTask(machine, task))) return;
    final fleet = shell.widget.machines.watching(machine);
    if (fleet == null) return shell._notWatchedYet(machine);
    shell.widget.machines.select(machine);
    fleet
      ..selectProject(task.project)
      ..selectTask(task.name);
    shell.widget.shell.goTo(Section.work);
    shell._openWork();
  }

  @override
  void openTerminal(Machine machine, BlockTask task, {required bool startedNow}) {
    final shell = _shell;
    if (!shell._beforeNavigation(Section.work, () => openTerminal(machine, task, startedNow: startedNow))) return;
    final fleet = shell.widget.machines.watching(machine);
    if (fleet == null) return shell._notWatchedYet(machine);
    final listed = fleet.tasks.where((each) => each.project == task.project && each.name == task.name).firstOrNull;
    if (listed == null) {
      unawaited(_openOnceListed(machine, fleet, task));
      return;
    }
    if (startedNow) {
      shell._workView.rememberStarted(machine.name, [listed], observed: fleet.tasks);
      shell._workView.showNewTerminal(machine.name, listed);
    }
    shell._openSession(listed, on: machine);
  }

  /// A task just started stands before the list is pushed: it is read once more, and one still missing is said.
  Future<void> _openOnceListed(Machine machine, FleetModel fleet, BlockTask task) async {
    try {
      await fleet.refresh(quietly: true);
    } on Exception catch (error) {
      // Said below as not listed, with nothing opened.
      windowLog.warn('The tasks could not be read to open a terminal: $error', machine: machine.name);
    }
    if (!_shell.mounted || !identical(_shell.widget.machines.watching(machine), fleet)) return;
    if (!fleet.tasks.any((each) => each.project == task.project && each.name == task.name)) {
      return _shell._say(
        '${machine.name} does not list ${task.name} yet, so its terminal was not opened.',
        on: machine,
      );
    }
    openTerminal(machine, task, startedNow: true);
  }

  @override
  Operations get operations => _shell.widget.operations;

  @override
  void openOperation(String id) {
    if (_shell.mounted) _shell.widget.shell.openOperation(id);
  }

  @override
  bool offerSignIn(Machine machine, FleetBackend backend, String agent, String label) =>
      _shell._offerTheSignInAStartNeeded(machine, backend, agent, label);

  @override
  Future<BlockAgents> agents(Machine machine) async {
    final fleet = _shell.widget.machines.watching(machine);
    if (fleet == null) {
      throw BlockRefusal('NotWatchedYet', '${machine.name} is not answering yet: it is being opened.');
    }
    return blockAgentsOn(fleet.backend, machine);
  }

  @override
  Future<bool> unlockVaultHere() async {
    try {
      await _shell._unlockMachine(Machine.local());
    } on Object catch (error) {
      windowLog.warn('This computer\'s vault was not opened for a building block: $error');
      return false;
    }
    // Never from the terminal's end alone: only this computer's own answer says it stands open.
    return isThisComputersVaultOpen();
  }

  @override
  Future<bool> handOnForgeTokenHere(String origin) async {
    final shell = _shell;
    if (!shell.mounted) return false;
    final String host;
    try {
      host = planningForgeHost(origin);
    } on OrganizationRefused catch (refused) {
      windowLog.warn('No forge token was handed on: ${refused.words}');
      return false;
    }
    try {
      await prepareForgeForPlanning(
        shell.context,
        'https://$host',
        shell._forges,
        open: shell.widget.sessions.openTerminal,
      );
      return true;
    } on OrganizationRefused catch (refused) {
      windowLog.warn('No token for $host was handed on: ${refused.words}');
      return false;
    } on Exception {
      windowLog.warn('No token for $host was handed on: the hand-on could not be confirmed.');
      return false;
    }
  }

  @override
  Future<bool> wizard(
    String block,
    BuildContext context, {
    required String title,
    required List<BlockWizardStep> steps,
    required Listenable changes,
    required String Function() startLabel,
    required Future<bool> Function() start,
    required bool Function() canCancel,
  }) => showBlockWizard(
    context,
    blocks: _shell.widget.blocks!.blocks,
    id: block,
    title: title,
    steps: steps,
    changes: changes,
    startLabel: startLabel,
    start: start,
    canCancel: canCancel,
  );

  @override
  Future<void> terminalHere(String? typedLine, {String? title, String? explanation}) async {
    final shell = switch (Platform.environment['SHELL']) {
      final given? when given.startsWith('/') && FileSystemEntity.isFileSync(given) => given,
      _ => '/bin/sh',
    };
    await runInATerminal(
      _shell.context,
      key: const Key('block-terminal'),
      title: title ?? 'Terminal on this computer',
      explanation:
          explanation ??
          (typedLine == null
              ? 'A terminal of your own account on this computer.'
              : 'A command is typed in below and not run. Read it, then press Enter to run it.'),
      machine: Machine.local(),
      command: [shell],
      open: _shell.widget.sessions.openTerminal,
      typedIn: typedLine,
      showCommand: false,
      stillWorking: 'The terminal stays open until you close it.',
      cancel: 'Close the terminal',
    );
  }

  @override
  Future<String?> chooseDirectory(String? initial) => pickAPlanningDirectory(initialDirectory: initial);

  @override
  Future<void> openLink(Uri address) => links.openLink(address);

  @override
  void openNeedsYou(String block, String? panel) =>
      _shell._openNeedsYou(panel == null ? null : BlockPanels.rowId(block, panel));

  @override
  void say(String words, Machine? machine) => _shell._say(words, on: machine);
}
