import 'shell_services.dart';

import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_block/porelo_block.dart' show BlockRefusal;

import '../app/start_terminals.dart';
import '../app/start_form.dart';
import '../app/finder_run.dart';
import '../app/daemon_life.dart';
import '../app/forge_tokens.dart';
import '../app/vault_acts.dart';
import '../app/push_trials.dart';
import '../app/card_in_wsl.dart';
import '../app/central_release.dart';
import '../app/run_here.dart' show WorkspaceRefused;
import '../app/identity.dart' show Identity, IdentityModel;
import '../app/desk.dart';
import '../app/installation_run.dart' show EntryWay;
import '../app/wsl.dart' show Wsl;
import '../app/log_files.dart';
import '../app/host_progress.dart' show HostProgress;
import '../app/host_forge_token.dart';
import '../app/host_pull_requests.dart' show PullRequestsRefusedRow;
import '../app/host_runs.dart';
import '../app/host_actions.dart';
import '../app/product.dart';
import '../app/forge_records.dart';
import '../app/machine_actions.dart';
import '../app/machine_functions.dart';
import '../app/project_forge.dart';
import '../app/window_leaving.dart';
import '../app/push_approval.dart';
import '../app/push_approval_acts.dart';
import '../app/block_navigation.dart';
import '../app/keyboard_home.dart';
import 'machine_details_dialog.dart';
import 'organization_host_pages.dart' show WatchedMachine;
import 'shell/server_identity.dart';
import 'shell/block_dialogs.dart';
import 'shell/push_dialogs.dart';
import '../app/machine_tools.dart';
import '../app/machine_clearing.dart';
import '../app/login_forward.dart';
import '../app/agent_sign_in.dart';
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
import '../app/vault.dart';
import '../app/vault_devices.dart' show sitsAtTheMachine;
import '../app/window_log.dart' show LogLevel;
import '../app/machines.dart';
import '../app/vault_unlock.dart';
import '../app/hand_in.dart';
import '../app/take_out.dart';
import 'choose_folder_dialog.dart';
import '../app/ssh_console.dart';
import '../app/work_actions.dart';
import '../app/running_work.dart';
import '../app/default_project.dart';
import '../app/default_sources.dart' show takeOutOfDefault;
import '../app/machine_page_start.dart';
import '../app/needs_you_acts.dart';
import '../app/page_project.dart';
import '../app/project_getting.dart';
import '../app/project_origin.dart';
import '../app/plan_chat.dart' show ChatRefused;
import '../app/provider_import.dart';
import '../app/running_shown.dart';
import '../app/tree_place.dart';
import 'shell/host_token_steps.dart';
import 'shell/organization_detail.dart';
import 'shell/work_dialogs.dart';
import 'shell/forget_dialogs.dart';
import 'shell/run_command.dart';
import 'shell/console_panel_acts.dart';
import 'shell/console_panel_view.dart';
import 'shell/shell_block_frame.dart';
import 'shell/shell_window.dart';
import 'shell/start_form_view.dart';
import '../app/key_recovery.dart';
import 'key_recovery_dialog.dart';
import 'organization_access_dialogs.dart';
import 'central_release_view.dart';
import 'clearing_view.dart';
import '../app/settings.dart';
import '../app/shell_command_ports.dart';
import '../app/shell_commands.dart';
import '../app/shell_model.dart';
import '../app/shell_wiring.dart';

import '../app/block_host.dart' show WindowBlockHost;
import 'block_shell.dart';

import 'package:porelo_frontend/client.dart';

import 'attention_view.dart';
import 'command_finder.dart';
import 'clearance_mode_view.dart';
import 'emergency_stop_view.dart';
import 'connection_wizard.dart';
import 'credentials_blocks.dart';
import '../app/fetch_here.dart';
import 'unlock_terminal.dart';
import 'project_deletion_view.dart';
import 'machine_details_page.dart';
import 'machine_projects_list.dart';
import 'filtered_list_section.dart';
import 'shell/daemon_dialogs.dart';
import 'shell/host_token_dialogs.dart';
import 'shell/vault_act_dialog.dart';
import 'start_agents_view.dart';
import 'widening_view.dart';
import 'gate_view.dart';
import 'push_trial_dialog.dart';
import 'leaving.dart';
import 'log_view.dart';
import 'host_key_dialog.dart';
import 'messages_view.dart';
import 'narrowing_view.dart';
import 'panes.dart';
import 'identity_view.dart';
import 'grant_view.dart';
import 'project_forge_view.dart';
import 'organization_dialogs.dart' show putProjectOnAMachine;
import 'organization_page.dart';
import 'other_account_dialog.dart';
import 'page_explanation.dart';
import 'page_words.dart';
import 'forges_page.dart';
import 'peers_view.dart';
import 'protected_words.dart';
import 'prepare_view.dart';
import 'shell/carry_credential.dart';
import 'sign_in_dialog.dart';
import 'shell/machine_body.dart';
import 'shell/machine_facts.dart';
import 'shell/machine_one_page.dart';
import 'shell/machine_section.dart';
import 'shell/machine_ways.dart';
import 'shell/machine_tool_page.dart';
import 'shell/machines_facts.dart';
import 'shell/opened_view.dart';
import 'shell/add_machine.dart';
import 'shell/project_page.dart';
import 'shell/put_project_here.dart';
import 'refusal.dart';
import 'runtime_notice_view.dart';
import 'tokens.dart';
import 'window_size.dart';
import 'work_page.dart';
import 'host_dialog.dart';
import 'host_give_up_view.dart';
import 'host_held_notice.dart' show confirmLift;
import 'shell/app_bar.dart';
import 'shell/explained.dart';
import 'shell/machine_area.dart';
import 'shell/my_projects.dart';
import 'shell/needs_you.dart';
import 'shell/organizations_facts.dart';
import 'shell/rail.dart';
import 'shell/work_area.dart';
import '../app/machine_acts.dart';
import '../app/project_acts.dart';
import '../app/run_porelo.dart' show PoreloNotStarted;
import 'task_view_acts.dart';
import '../app/service_forward.dart' show letGoOfTheServiceForwards;
import '../telemetry/press_binding.dart';
import 'shell/about_dialog.dart';
import 'shell/forge_pages.dart';
import 'shell/forges_views.dart';
import 'shell/keep_resolved_dialog.dart';
import 'shell/organization_pages.dart';
import 'shell/project_dialogs.dart';
import 'shell/ready_relays_dialog.dart';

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

  /// The controllers this window builds once, and the listeners and hooks it sets on what it was given and holds.
  late final ShellWiring _wiring;

  /// Forgets what the pages kept of [machine], which is no longer watched.
  void _forgetPagesOf(Machine machine) {
    if (_forgeOpen?.machine == machine) _forgeOpen = null;
    _groupOpeners.remove((machine, _Group.agents))?.dispose();
    _groupOpeners.remove((machine, _Group.providers))?.dispose();
    _destinationCards.remove(machine);
    _sectionRetries.remove(machine);
    _machineActs.vaultAskedFor.remove(machine);
  }

  /// Forgets the host page open under *Machines* and what it was opened from.
  void _leaveMachines() {
    _organizationHost = null;
    _organizationHostFrom = null;
  }

  /// Forgets what a detail page was opened from where it is not the organization named.
  void _dropOriginsNotOf(String? name) {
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

  Machine get _toolMachine {
    final place = widget.services.shell.place;
    return place.section == Section.machine &&
            place.machine != null &&
            widget.services.machines.all.contains(place.machine)
        ? place.machine!
        : widget.services.machines.current;
  }

  Vault get _vault => _wiring.watch.toolsFor(_toolMachine).vault;

  final _openedFocus = FocusNode(debugLabel: 'opened');

  /// What the window does for the building blocks.
  late final ShellBlockFrame _blockFrame = ShellBlockFrame(
    mounted: () => mounted,
    services: () => widget.services,
    context: () => context,
    workView: _workView,
    openPageMachine: _openPageMachine,
    beforeNavigation: _blockNavigation.beforeNavigation,
    notWatchedYet: _notWatchedYet,
    openWork: _openWork,
    openSessionOn: _openSession,
    unlockMachine: _unlockMachine,
    signInOn: (signIn, machine) => _startTerminals.signInOn(signIn, machine),
    openNeedsYouRow: _openNeedsYou,
    sayOn: _say,
    openChat: _openChat,
    showConsoleIn: _console.show,
    closeConsoleIn: _console.closeFor,
    isInNoOrganization: (machine, project) async {
      var sure = false;
      // Read for a refusal the person only reads, so an unknown forge key found in it opens no question.
      await _forgeTrust.quietly(
        () async =>
            sure = mounted && await surelyInNoOrganization(widget.services.machines, machine, project, _organization),
      );
      return sure;
    },
  );

  /// The side panel with one task's console, beside whatever page is shown.
  late final ConsolePanelActs _console = ConsolePanelActs(
    sessions: widget.services.sessions,
    machines: widget.services.machines,
    sayEverywhere: (words) {
      if (mounted) _sayEverywhere(words);
    },
    openTaskPage: (machine, task) => _blockFrame.openTask(machine, task),
  );
  final _scaffold = GlobalKey<ScaffoldState>();

  /// Starting the agent each repository of a project names, at one click.
  final _startingAgents = StartAgents();
  // The frame's own focus, so the keyboard works the moment the window opens and after anything
  // open over it closes.
  final _frameFocus = FocusNode(debugLabel: 'frame');

  /// Stores a forge token a host says is missing, by the command the host names; what it refused is asked again.
  late final _forgeTokens = HostForgeTokens(
    widget.services.machines.setup.runOnTheMachine,
    onStored: (machine) => widget.services.machines.watching(machine)?.pullRequests.askAgain(),
  );

  /// A host that says the person's forge token is missing has it stored by itself, once in this window's run.
  void _storeMissingForgeTokens() {
    for (final row in _wiring.attention.openRows) {
      if (row.value case PullRequestsRefusedRow(:final machine, refusal: final MissingHostForgeToken missing)) {
        _forgeTokens.heard(machine, missing);
      }
    }
  }

  /// The host `main`s brought to central from a project's page, and what each said last.
  final _centralReleases = CentralReleases();

  /// A file being handed to work, and the last one's outcome.
  final _handing = HandingIn();
  final _takingOut = TakingOut();

  /// What the open work's name has been handed, asked when it opens.
  final _handIns = HandInRecord();

  /// The sign-ins a start was refused for, offered under *Needs you* until the machine says signed in.
  final _signInsNeeded = SignInsNeeded();

  /// This build's version, stamped by the package build; a build from source says so.
  static const _version = windowVersion;

  String _pageKind() => widget.services.shell.place.kind;

  @override
  void initState() {
    super.initState();
    PressBinding.page = _pageKind;
    final services = widget.services;
    services.gate.taskShown = (backend, project, task) =>
        _fleetOn(backend)?.shownOfTask(project: project, task: task) ?? taskNameShown([task]);
    _wiring = ShellWiring(
      machines: services.machines,
      shell: services.shell,
      settings: services.settings,
      operations: services.operations,
      starting: services.starting,
      sessions: services.sessions,
      notifications: services.notifications,
      vault: services.vault,
      connections: services.connections,
      inventory: services.inventory,
      authentication: services.authentication,
      readiness: services.readiness,
      hostAccess: services.hostAccess,
      blocks: services.blocks,
      organizationSource: services.organizationSource,
      keys: () => widget.services.vault.devices.store,
      refreshSeconds: () => widget.services.settings.refreshSeconds,
      identity: () => widget.services.identity,
      readHostAccessAgain: () async => widget.services.hostAccess?.readAgain(),
      // This computer's own daemon, asked afresh over its own socket for each run: its vault keeps hosts' identities.
      identities: () async {
        final here = widget.services.thisComputer();
        await here.open();
        return here;
      },
      organization: () => _organization,
      hostConnections: () => _hostConnections,
      forgeRecords: () => _forgeRecords,
      forgeTrustQuietly: (reads) => _forgeTrust.quietly(reads),
      centralReleases: _centralReleases,
      declaredHandOn: () => _declaredHandOn,
      tokens: () => _tokens,
      signInsNeeded: _signInsNeeded,
      sectionReadAt: _sectionReadAt,
      workView: _workView,
      railChanges: () => _blocks?.railChanges,
      blockAbout: () => _blocks?.aboutChanges,
      hasBlocks: () => _blocks != null,
      readBlocks: () => unawaited(_blocks?.refresh()),
      frame: () => _blockFrame,
      beforeNavigation: _blockNavigation.beforeNavigation,
      blockAbove: (place) => _blocks?.above(place),
      openBlockRows: _openBlockRows,
      revealTheBlocksRow: _blockNavigation.revealTheBlocksRow,
      blocksSaid: _blocksSaid,
      prepareForgeWrite: (repository, {forgeAdapter}) {
        if (!mounted) {
          throw const OrganizationRefused(
            'The window that asked for this write is closed; nothing was written.',
            answered: false,
          );
        }
        // Only a Porelo of this computer has a vault porelo-client can take a token from; without one the command
        // itself says what it needs. In a WSL distribution it is out of the command's reach.
        if (desk.isWindows || !widget.services.machines.poreloIsInstalledHere) return Future<void>.value();
        return prepareOrganizationForge(
          context,
          repository,
          forgeAdapter: forgeAdapter,
          open: widget.services.sessions.openTerminal,
        );
      },
      confirmForgeHost: _forgeTrust.ask,
      askForgeToken: (arguments, {changes = false}) => _forgeTrust.token(
        arguments,
        // The window may have closed while an earlier terminal stood.
        () async => !mounted
            ? null
            : askForgeTokenHere(
                context,
                arguments,
                changes: changes,
                secrets: widget.services.settings.secretsFile,
                open: widget.services.sessions.openTerminal,
              ),
      ),
      sayTheSettingsWereDropped: services.settingsDropped ? _sayTheSettingsWereDropped : null,
      afterWrite: _afterWrite,
      listedOn: (host) => _hostTokenSteps.listedOn(host),
      handOnDeclaredTokens: () =>
          _hostTokens.handOnDeclaredTokens(stillHere: () => mounted, heardFrom: _hostTokenSteps.heardFrom),
      askHostsOnce: _askHostsOnce,
      homeserversChanged: _homeserversChanged,
      storeMissingForgeTokens: _storeMissingForgeTokens,
      leaveSignIns: () => _startForm.leaveTheSignInsOfForgottenMachines(),
      forgetPages: _forgetPagesOf,
      dropOriginsNotOf: _dropOriginsNotOf,
      leaveMachines: _leaveMachines,
      daemonLife: () => _daemonLife,
      goToHealth: () => _treePlace.goToMachineSection(MachineSection.health),
      unlock: _unlockMachine,
      actedOn: () => _fleet,
      toolMachine: () => _toolMachine,
      signInOn: (signIn, machine) => _startTerminals.signInOn(signIn, machine),
      startRefusedLate: (id) {
        // Only where its operation is still what the person looks at: elsewhere its page offers the same.
        final onScreen = switch (widget.services.shell.opened) {
          OperationOpened(id: final shown) => shown == id,
          _ => false,
        };
        if (onScreen && (ModalRoute.of(context)?.isCurrent ?? true)) _chooseAgain(id);
      },
      onReady: (host) => _hostActions.hostReady(host, connect: _connectHost, say: _say),
      say: _say,
      openNeedsYou: _openNeedsYou,
      moveKeyboard: _keyboardHome.move,
      leaveTheSessionWithItsPage: _leaveTheSessionWithItsPage,
      letGo: _letGo,
      notWatchedYet: _notWatchedYet,
      changed: () => setState(() {}),
      afterTheFrame: (run) => WidgetsBinding.instance.addPostFrameCallback((_) => run()),
      open: () => mounted,
    );
    _wiring.start();
    _wiring.hostRuns.bringIdentity = _serverIdentity.bring;
    // A block that refuses the level the window starts with is said now, not only in the log.
    widget.services.blocks?.levelRefusals.addListener(_levelRefusalsChanged);
    widget.services.machines.addListener(_followTheList);
    unawaited(_tellTheBlocksLevel(widget.services.settings.logLevel.value, atStart: true));
  }

  // The menu names what a block refused, or no longer refuses, whichever window asked.
  void _levelRefusalsChanged() {
    if (mounted) setState(() {});
  }

  /// Says, once the frame is drawn, that the settings from before Porelo organizations were dropped.
  void _sayTheSettingsWereDropped() => WidgetsBinding.instance.addPostFrameCallback((_) {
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

  /// What follows a change the organization's store took: a project it no longer has is nowhere in a block, and an
  /// account stored on the way is listed with this computer's.
  void _afterWrite(OrganizationChange change, Map<String, String> input) {
    if (change == OrganizationChange.createOrganization) {
      final here = widget.services.machines.all.where((each) => each.isThisComputer).firstOrNull;
      if (here != null) unawaited(_forgeTokenVault(here).afterStore?.call());
    }
    if (change == OrganizationChange.removeProject && input['project'] != null) {
      widget.services.blocks?.projectGone(input['project']!);
      unawaited(_blocksForget(widget.services.machines.current, input['project']!));
    }
  }

  /// [page] staying built beneath [start], where one is open.
  Widget _beneath(Widget? start, Widget page) => BeneathTheStart(start: start, page: page);

  late final _forgeTrust = ForgeTrustAsking((host) => trustOrganizationForge(context, host));

  /// The panel Needs you is asked to show, until it did.
  final _needsYouLead = ValueNotifier<String?>(null);

  /// Opens Needs you, at the row [row] where one is given.
  void _openNeedsYou(String? row) {
    if (!mounted || !_blockNavigation.beforeNavigation(Section.attention, () => _openNeedsYou(row))) return;
    _needsYouLead.value = row;
    widget.services.shell.goTo(Section.attention);
  }

  void _blocksSaid() {
    if (mounted) setState(() {});
  }

  void _openBlockRows() {
    if (!mounted) return;
    widget.services.shell.openAtStart(_blocks?.openAtStart ?? const []);
    _blockNavigation.revealTheBlocksRow();
  }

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

  /// Stops setup not yet at its server, preserves remote work, and releases this window's forwards.
  Future<AppExitResponse> _letGo() async {
    final leaves = await WindowLeaving(widget.services.machines).letGo(
      confirmBlocks: _blockNavigation.confirmBlocks,
      confirmQuit: (running, waiting) => confirmQuit(
        context,
        running: running,
        waiting: waiting,
        unread: _wiring.attention.workUnread,
        preparing: _wiring.hostRuns.preparing.map((run) => run.project).toList(),
        continuingSetup: [
          for (final run in _wiring.hostRuns.preparing)
            if (run.running && !run.session.notYetAtTheServer) run.project,
        ],
        keepingIdentities: _wiring.hostRuns.keepingIdentities,
        onLeave: _wiring.hostRuns.leave,
      ),
      letGoOfTheForwards: letGoOfTheForwards,
      letGoOfTheServiceForwards: letGoOfTheServiceForwards,
      letGoOfTheViews: widget.services.views.letGo,
      stillThere: () => mounted,
    );
    return leaves ? AppExitResponse.exit : AppExitResponse.cancel;
  }

  late final _keyboardHome = KeyboardHome(
    open: () => mounted,
    // A session on screen holds the keyboard as much as anything opened over the frame.
    anythingOpen: () =>
        widget.services.shell.anythingOpen || (widget.services.sessions.anyUnderRunning && _runningIsShown),
    afterTheFrame: (run) => WidgetsBinding.instance.addPostFrameCallback((_) => run()),
    focusOpened: _openedFocus.requestFocus,
    frameHasFocus: () => _frameFocus.hasFocus,
    focusFrame: _frameFocus.requestFocus,
  );

  Machine? get _machinePlaceOwner {
    final place = widget.services.shell.place;
    final machine = place.machine;
    return place.section == Section.machine &&
            machine != null &&
            widget.services.machines.all.contains(machine) &&
            !_wiring.hostRuns.preparing.any((run) => run.name == machine.name)
        ? machine
        : null;
  }

  /// Builds the commands of this moment: what they read is true when asked, and their actions call this shell's flows.
  ShellCommands get _commandBuilder => ShellCommands(
    ports: _commandPorts,
    machines: widget.services.machines,
    settings: widget.services.settings,
    shell: widget.services.shell,
    operations: widget.services.operations,
    notifications: widget.services.notifications,
    hostRuns: _wiring.hostRuns,
    runs: _wiring.starts.runs,
    signInsAfterAFailedStart: _wiring.starts.signInsAfterAFailedStart,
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
    changeVm: (machine, start) => unawaited(changeThisComputersVm(context, widget.services, machine, start: start)),
    blockCommands: () => _blocks?.commands ?? const <Command>[],
    blockLogFiles: () => _blocks?.logFiles ?? const <(String, String)>[],
    blockLevelRefusals: () => _blocks?.levelRefusals ?? const <String>[],
    organizationFactsCommands: _organizationFactsCommands,
    putProjectHere: _putProjectHere,
    chooseTreePlace: _treePlace.choose,
    openTheLog: _openTheLog,
    tellTheBlocksLevel: _tellTheBlocksLevel,
    waitWhyNot: _waitWhyNot,
    startTheRunAgain: (machine, task) => unawaited(
      _wiring.starts.again(
        machine,
        task,
        confirm: (notice) async =>
            mounted &&
            await confirmStartAgain(
              context,
              task: task.shown,
              machine: machine.isThisComputer ? 'this machine' : machine.name,
              notice: notice,
            ),
      ),
    ),
    toolsFor: _wiring.watch.toolsFor,
    vault: () => _vault,
    refreshMachine: _refreshMachine,
    unlockMachine: _unlockMachine,
    unlockFor: _unlockFor,
    takeDown: _takeDown,
    giveUpHost: _giveUpHost,
    showRecoveryCode: _serverIdentity.showCode,
    whyNoRecoveryCode: _serverIdentity.whyNot,
    openHostRun: _openHostRun,
    runSetupAgain: (machine) => askToRunSetupAgain(
      context,
      host: machine.name,
      people: widget.services.settings.hostUp(machine.hostProject)?.preparationSettings.people,
      run: (people) => unawaited(_wiring.hostRuns.again(machine.hostProject, people: people)),
    ),
    openTheTakeDownDialog: _machineWays.takeOffServer,
    actOn: _actOn,
    openFinder: _openFinder,
    checkWorkCanStart: ({repository}) => _startForm.checkWorkCanStart(repository: repository),
    askToRemove: _askToRemove,
    askWhichLog: _askWhichLog,
    openSession: _openSession,
    openView: (machine, task) => unawaited(openTaskView(context, widget.services.views, machine, task)),
    holdsView: (machine, task) => widget.services.views.holds(machine, task.name),
    openWork: _openWork,
    recreate: _recreate,
    nameTheWork: _nameTheWork,
    widenTheWork: () => _runningWork.widen(),
    enforceOnTheWork: () => _runningWork.enforce(),
    narrowTheWork: () => _runningWork.narrow(),
    talkForTheWork: (task) => _runningWork.talk(task),
    roomOfTheWork: (task) => _runningWork.room(task),
    tellTheWork: (task) => _runningWork.tell(task),
    handInTo: (task) => _runningWork.handIn(task),
    takeBackFrom: (task) => _runningWork.takeBack(task),
    takeOutOf: (task) => _runningWork.takeOut(task),
    whyNotTakeOut: _takingOut.whyNot,
    refreshFromItsSource: (task) => _runningWork.refreshFromItsSource(task),
    certifyAgain: (task) => _workActions.certifyAgain(task, notWatchedYet: _notWatchedYet, stillThere: () => mounted),
    openTheGate: _openTheGate,
    openEgress: _openEgress,
    removeWhatWasBuilt: _removeWhatWasBuilt,
    whyNoRemoval: _whyNoRemoval,
    clearTheProject: _clearTheProject,
    startTheAgents: (name) => _startForm.startTheAgents(name),
    checkTheMachine: _checkTheMachine,
    startThenCheck: _startThenCheck,
    showTheProviders: _showTheProviders,
    prepareTheProject: _prepareTheProject,
    showTheForges: _showTheForges,
    showTheBackups: _showTheBackups,
    syncTheUpstream: _projectActs.syncTheUpstream,
    startWork: ({repository}) => _startForm.startWork(repository: repository),
    startInDefault: _startInDefault,
    openItsForge: _openItsForge,
    itsForgeIsMissing: _itsForgeIsMissing,
    showTheDefault: _showTheDefault,
    showAgents: _showAgents,
    showTheVault: _showTheVault,
    showConnections: _showConnections,
    showDestinations: _showDestinations,
    stopEverything: _stopEverything,
    stopEverywhere: _stopEverywhere,
    letItRunOn: _letItRunOn,
    addAMachine: () => _addAMachine(),
    openPrepare: _openPrepare,
    startTheDaemon: _startTheDaemon,
    stopTheDaemon: _stopTheDaemon,
    forget: _forget,
    clearTheMachine: _clearTheMachine,
    showAbout: _showAbout,
    refreshAll: _wiring.refresh.refreshAll,
    actOnTheVault: _actOnTheVault,
    askKeepResolved: _askKeepResolved,
    askReadyRelays: _askReadyRelays,
    addAUser: _addAUser,
    addADrive: _machineWays.setUpTheDrive,
    makeTheVault: _machineActs.makeTheVault,
    notWatchedYet: _notWatchedYet,
    openPageProject: _pageProject.open,
    giveTokenFor: _hostTokenSteps.giveTokenFor,
    showTheWorkOf: _showTheWorkOf,
    heardFrom: _hostTokenSteps.heardFrom,
    onTheOrganizationsPage: _onTheOrganizationsPage,
    bringToCentral: _bringToCentral,
    storeCentralToken: _storeCentralToken,
  );

  /// Tells every block the level the person chose, and says where one keeps another.
  Future<void> _tellTheBlocksLevel(LogLevel level, {bool atStart = false}) async {
    final blockLevel = WindowBlockHost.levelOf(level);
    final window = widget.services.blocks;
    final said =
        await (atStart ? window?.tellAtStart(blockLevel) : window?.chooseLevel(blockLevel)) ?? const <String>[];
    if (!mounted) return;
    // At the start the menu line alone says it: a bar at each start would hide what the window itself has to say.
    if (said.isNotEmpty && !atStart) _sayEverywhere(said.join('\n'));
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

  Future<void> _refreshMachine(Machine machine) async {
    if (!mounted || !widget.services.machines.all.contains(machine)) return;
    final fleet = widget.services.machines.watching(machine);
    if (fleet == null) return _notWatchedYet(machine);
    final tools = _wiring.watch.toolsFor(machine);
    await fleet.refresh();
    if (!_wiring.watch.stillWatching(machine, tools) || fleet.reachability != Reachability.connected) return;
    await tools.run(() => tools.vault.lookAt(fleet.backend, machine.name));
  }

  /// What a machine's page adds to it and takes off it.
  late final MachineWays _machineWays = MachineWays(
    context: () => context,
    services: () => widget.services,
    hostRuns: () => _wiring.hostRuns,
    view: () => _organization?.view,
    removeFromOrganization: () => _removeFromOrganization,
  );

  /// Gives [host] up for good in a terminal of this computer, and says what came of it with each key.
  Future<void> _giveUpHost(String host) => giveHostUp(
    context,
    host: host,
    // Read afresh: a link is a button only on the forge the organization names now.
    centralForge: () async => (await _organization?.source.read())?.address,
    openLink: (link) => unawaited(desk.open('$link')),
    open: widget.services.sessions.openTerminal,
    begin: () => _wiring.hostRuns.beginGiveUp(host),
    done: (outcome) => _wiring.hostRuns.endGiveUp(host, allGone: outcome.allGone),
  );

  /// What is done to a machine from its page or menu, asked of the use cases through this window.
  late final MachineActs _machineActs = MachineActs(
    machines: widget.services.machines,
    stopping: widget.services.stopping,
    actions: () => _machineActions,
    toolsFor: _wiring.watch.toolsFor,
    stillWatching: _wiring.watch.stillWatching,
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
    blocksForget: _blocksForget,
    openOperation: widget.services.shell.openOperation,
    goToMachines: () => widget.services.shell.goTo(Section.machines),
  );

  /// The organization's pages, drawn from what this window holds and acting through it.
  late final OrganizationPages _organizationPages = OrganizationPages(
    settings: widget.services.settings,
    machines: widget.services.machines,
    identity: widget.services.identity,
    connections: _hostConnections,
    hostRuns: _wiring.hostRuns,
    keys: _keys,
    giveToken: _tokens.give,
    tokenBusy: _tokens.busy,
    openPageMachine: _openPageMachine,
    onPrepare: () => _prepareThisMachine,
    preparing: _preparingFor,
    onProtocol: _openHostRun,
    prepareMachine: () =>
        _commandBuilder.all().where((command) => command.id == 'host.prepare' && command.visible).firstOrNull,
    takeOff: (host) => _commandBuilder.takeOffCommand(host),
    chooseTreePlace: _treePlace.choose,
    getting: _projectGetting,
    startHere: _startOnThisMachine,
  );

  /// Brings an organization's project to this computer without starting work.
  late final ProjectGetting _projectGetting = ProjectGetting(widget.services.machines);

  /// Starts work in [repository] of [project] on this computer, from a page that belongs to no machine.
  void _startOnThisMachine(String project, String repository) {
    final machine = thisMachine(widget.services.machines);
    if (machine == null) return;
    widget.services.machines.select(machine);
    widget.services.machines.watching(machine)?.selectProject(project);
    unawaited(_startForm.startWork(repository: repository));
  }

  Future<void> _takeDown(Machine machine) =>
      _projectActs.takeDown(machine, openDialog: (_) => _machineWays.takeOff(machine));

  /// The servers' identities in KeePassXC and on paper.
  late final ServerIdentity _serverIdentity = ServerIdentity(
    context: () => context,
    machines: widget.services.machines,
    runs: () => _wiring.hostRuns,
    settings: widget.services.settings,
    pick: widget.services.pickAFile,
    open: widget.services.sessions.openTerminal,
  );

  /// What a confirmed take-down asks of the organization, wherever it was opened: its machine off the list.
  Future<String?> Function(String host)? get _removeFromOrganization => switch (_organization) {
    final organization? => (host) => organization.write(OrganizationChange.removeHost, {'host': host}),
    null => null,
  };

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
      MachineClearing(
        fleet.backend,
        machineName: widget.services.machines.current.name,
        project: project,
        tasks: () => fleet.tasks,
      ),
    ),
  );

  Future<void> _openHostRun(HostPreparation run) => openHostRunDialog(
    context,
    run: run,
    hostRuns: _wiring.hostRuns,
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
    await openClearing(context, MachineClearing(fleet.backend, machineName: machine.name, tasks: () => fleet.tasks));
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
    openDialog: (deleting, onRemove) => openProjectDeletion(
      context,
      deleting: deleting,
      fleet: fleet,
      machine: fleet.machine ?? 'the machine',
      onRemove: onRemove,
    ),
  );

  /// Tells the building blocks that [project] on [machine] is gone, and says what each answers.
  Future<void> _blocksForget(Machine machine, String project) async {
    for (final words in await _blocks?.forget(machine.name, project) ?? const <String>[]) {
      if (mounted) _say(words, on: machine);
    }
  }

  /// Asks whether this machine can run anything, and shows what it said. Asked, never polled.
  Future<void> _checkTheMachine({Machine? on}) async {
    _treePlace.goToMachineSection(MachineSection.health, on: on);
  }

  /// The forges the adapters of every watched machine whose list of work was read serve.
  late final ForgeRecords _forgeRecords = ForgeRecords(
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
    await showTheDefaultOf(
      context,
      machine: widget.services.machines.current,
      fleet: _fleet,
      notWatchedYet: _notWatchedYet,
    );
    if (mounted) await _fleet?.refresh(quietly: true);
  }

  /// Starts work in `default`: the form opens at once, and its first step names the repository.
  Future<void> _startInDefault({String? repository}) =>
      _startWorkIn(defaultProject, repository: repository, namesFirst: true);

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
    return known == null ? null : whyNoWaitingChanges(known);
  }

  /// The changes to the selected project's own repository that wait at this machine.
  Future<void> _openItsForge() => _projectActs.openItsForge(show: (changes) => showWaitingChanges(context, changes));

  /// The dialogs open for chats that were not opened: whoever asked for the same chat at once shares one.
  final _chatsRefused = Map<ChatRefused, Future<void>>.identity();

  /// Opens [conversation] of [project] on [machine] in the person's own chat client, asking their name there where it
  /// is not known yet, and says in a dialog why it could not be opened.
  Future<void> _openChat(Machine machine, String project, String conversation) async {
    try {
      await _wiring.planChats.open(
        machine,
        project,
        conversation,
        askName: (machine) async => mounted ? askChatName(context, machine) : null,
      );
    } on ChatRefused catch (refused) {
      if (!mounted || refused.left) return;
      await (_chatsRefused[refused] ??= showChatRefused(context, refused).whenComplete(() {
        _chatsRefused.remove(refused);
      }));
    }
  }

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
    _treePlace.goToMachineSection(MachineSection.credentials, on: on);
  }

  void _showDestinations({Machine? on}) {
    final machine = on ?? widget.services.machines.current;
    _treePlace.goToMachineSection(MachineSection.credentials, on: machine);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final there = _destinationCards[machine]?.currentContext;
      if (there != null && there.mounted) unawaited(Scrollable.ensureVisible(there));
    });
  }

  /// Asks step by step what to declare, declares it, and brings its value to the machine the way
  /// the wizard settled on. What stays on the view afterwards is the way to try the value again.
  Future<void> _addAConnection({Machine? on, String address = '', bool forAForge = false}) =>
      _machineActs.addAConnection(
        on: on,
        ask: (machine, fleet, tools, check) => askForAConnection(
          context,
          address: address,
          forAForge: forAForge,
          adapters: tools.connections.adapters,
          adapterProblem: tools.connections.problem,
          readAdapters: fleet.backend.adapters,
          readCredentials: fleet.backend.credentials,
          installForge: (context, forge, isThere) =>
              installationOn(context, widget.services, machine: machine, offered: [forge], isThere: isThere),
          keys: fleet.backend.sshKeys,
          check: check,
          pick: widget.services.pickAFile,
          keysAt: widget.services.machines.setup.sshDirectory,
          makeTheVault: makeCommandFor(machine) != null ? () => _machineActs.makeTheVault(on: machine) : null,
          openTheVault: unlockCommandFor(machine) != null ? () => _unlockMachine(machine) : null,
        ),
      );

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

  Future<void> _askReadyRelays() async {
    final count = await askReadyRelays(context, widget.services.settings);
    if (mounted && count != null) await widget.services.settings.setReadyRelays(count);
  }

  /// Every forge the machines know.
  void _showTheForges() => widget.services.shell.goTo(Section.forges);

  /// The forge whose page is open, with the machine it reads and acts on; null before one was opened.
  OpenedForge? _forgeOpen;

  /// Opens [forge]'s repositories as a page.
  void _openTheForge(OpenedForge forge) {
    setState(() => _forgeOpen = forge);
    widget.services.shell.goTo(Section.forge);
  }

  /// Connects a forge on [machine] by the wizard its credentials page has, then reads its credentials again: the forge
  /// is listed by the account stored for it.
  Future<void> _connectAForge(Machine machine, {String? address}) async {
    await _addAConnection(on: machine, address: address ?? '', forAForge: true);
    if (!mounted) return;
    _forgeRecords.askAgain();
    await _forgeTokenVault(machine).afterStore?.call();
    if (!mounted) return;
  }

  /// The organization this computer reads, kept while the shell lives so that its last list outlives the page.
  /// The host whose page is open under *Machines*, where this computer reads an organization.
  String? _organizationHost;

  /// The exact list to return to after opening an organization machine.
  ShellPlace? _organizationHostFrom;

  late final Organization? _organization = widget.services.organizationSource == null
      ? null
      : (Organization(widget.services.organizationSource!)
          // Only the real organization asks this computer's vault: a stand-in's refusals are no vault's.
          ..thisComputersVaultShut = widget.services.organizationSource is PoreloOrganizationSource
              ? () async => widget.services.machines.poreloIsInstalledHere ? await isThisComputersVaultShut() : null
              : null
          ..openThisComputersVault = (() => _unlockMachine(Machine.local())));

  late final HostConnections? _hostConnections =
      widget.services.hostConnections ??
      (_organization == null ? null : widget.services.connectionsFor?.call(_organization));

  /// The organization's people, projects, hosts and owners.
  /// A person's key commands, run through the terminal.
  late final _keys = KeyCommands(
    receipts: SettingsReceipts(widget.services.settings),
    secretsFile: () => widget.services.settings.secretsFile,
  );

  Widget _organizationPage() {
    final organization = _organization;
    return _opened() ??
        (organization == null
            ? const SizedBox.shrink()
            : _organizationPages.page(
                organization,
                place: widget.services.shell.place,
                refresh: _wiring.refresh.organizationPageRefresh,
                showHostOnMachines: (host, from) {
                  setState(() {
                    _organizationHostFrom = from;
                    _organizationHost = host;
                  });
                  widget.services.shell.goTo(Section.machines);
                },
              ));
  }

  /// The vault of [machine], where an account of a forge is stored.
  ForgeTokenVault _forgeTokenVault(Machine machine) => forgeTokenVaultOf(
    machine,
    machines: widget.services.machines,
    open: widget.services.sessions.openTerminal,
    toolsFor: _wiring.watch.toolsFor,
    stillWatching: _wiring.watch.stillWatching,
  );

  /// The credentials the machine shown holds, read with its vault; another machine's never.
  List<CredentialRecord>? get _heldConnections => heldOn(widget.services.machines.current, _vault);

  /// Every forge, as a page beside Machines and Projects. The vault of the machine shown is read for it too, since it
  /// holds the accounts.
  Widget _forgesPage() {
    _machineActs.keepTheVaultButtonTrue(widget.services.machines.current, _fleet);
    return _forgesPageItself();
  }

  Widget _forgesPageItself() =>
      _opened() ??
      forgesPageOf(
        settings: widget.services.settings,
        machines: widget.services.machines,
        vault: _vault,
        records: _forgeRecords,
        organization: _organization,
        keyCheck: widget.services.forgeKeyCheck,
        tokenVault: _forgeTokenVault,
        connect: _connectAForge,
        openForge: _openTheForge,
      );

  /// One forge's repositories, as a page; every forge where none was opened.
  Widget _forgePage() {
    final forge = _forgeOpen;
    if (forge == null) return _forgesPage();
    return _opened() ??
        forgePageOf(
          settings: widget.services.settings,
          machines: widget.services.machines,
          forge: forge,
          records: _forgeRecords,
          vault: _wiring.watch.toolsFor(forge.machine).vault,
          addressOf: _addressOf,
          tokenVault: _forgeTokenVault,
          connect: _connectAForge,
          goBack: () => widget.services.shell.goTo(Section.forges),
          openProject: (repository) => unawaited(
            openProjectOfRepository(
              context,
              repository,
              machines: widget.services.machines,
              addressOf: _addressOf,
              openPageProject: _pageProject.open,
            ),
          ),
          startInDefault: _startInDefault,
          changesWaiting: (fleet, machine, repository) => showChangesWaitingIn(
            context,
            repository,
            machines: widget.services.machines,
            fleet: fleet,
            machine: machine,
          ),
        );
  }

  /// Builds a project's environment without starting anything, at a depth somebody chooses.
  Future<void> _prepareTheProject() => _projectActs.prepareTheProject(
    askDepth: (project) async => (await askHowMuchToBuild(context, project: project))?.name,
  );

  /// Shows what this machine can authenticate against, and where each credential belongs.
  Future<void> _showTheProviders({Machine? on}) async {
    final machine = on ?? widget.services.machines.current;
    _treePlace.goToMachineSection(MachineSection.agents, on: machine);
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
  Future<void> _stopEverything({Machine? on}) {
    final machine = on ?? widget.services.machines.current;
    return _machineActs.stopEverything(
      on: machine,
      openStop: (stopping, backend) => openEmergencyStop(
        context,
        stopping: stopping,
        machine: machine.name,
        projectOf: (name) =>
            widget.services.machines.watching(machine)?.tasks.where((task) => task.name == name).firstOrNull?.project,
        onStopEverything: () => stopping.stopEverything(backend),
        fleet: widget.services.machines.watching(machine),
      ),
    );
  }

  /// Asks to lift the emergency stop's hold on [on], or on the current machine where none is named.
  Future<void> _letItRunOn({Machine? on}) async {
    final machine = on ?? widget.services.machines.current;
    final fleet = widget.services.machines.watching(machine);
    final hold = fleet?.holds?.emergency;
    if (fleet == null || hold == null) return;
    await confirmLift(context, fleet: fleet, host: machine.name, hold: hold);
  }

  /// The same stop, on every machine at once.
  Future<void> _stopEverywhere() => openEmergencyStopEverywhere(
    context,
    machines: <String, FleetBackend>{
      for (final machine in widget.services.machines.all)
        if (widget.services.machines.watching(machine) case final fleet?) machine.name: fleet.backend,
    },
    fleets: {
      for (final machine in widget.services.machines.all) machine.name: ?widget.services.machines.watching(machine),
    },
  );

  /// Shows what the vault holds, asked every time it is opened.
  Future<void> _showTheVault({Machine? on}) async {
    _treePlace.goToMachineSection(MachineSection.credentials, on: on);
  }

  /// Enrolls this device, opens the store with it, or shuts it: the button's act, or a menu's.
  Future<void> _actOnTheVault(VaultAct act, {Machine? on}) async {
    final machine = on ?? widget.services.machines.current;
    if (!mounted || !widget.services.machines.all.contains(machine)) return;
    final tools = _wiring.watch.toolsFor(machine);
    final backend = widget.services.machines.watching(machine)?.backend;
    if (backend == null) return _notWatchedYet(machine);
    await showVaultAct(
      context,
      act,
      VaultActing(
        machine: machine,
        tools: tools,
        backend: backend,
        stillWatching: () => _wiring.watch.stillWatching(machine, tools),
      ),
    );
  }

  /// Shows what agents this machine has, asked every time it is opened.
  Future<void> _showAgents({Machine? on}) async {
    final machine = on ?? widget.services.machines.current;
    _treePlace.goToMachineSection(MachineSection.agents, on: machine);
    WidgetsBinding.instance.addPostFrameCallback((_) => _opensGroup(machine, _Group.agents).open());
  }

  /// Stops watching the machine being acted on, and goes back to what needs a person.
  /// What forgetting a machine does, said before it is done.
  Future<void> _forget({Machine? on}) {
    final machine = on ?? widget.services.machines.current;
    return _machineActions.forget(
      machine,
      warns: MachineActions.warnsOnForgetting(machine, _organization?.view, widget.services.settings),
      asks: ForgetDialogs(
        context: () => context,
        hostCommands: (machine) => _commandBuilder.hostCommands(machine),
        services: () => widget.services,
      ),
    );
  }

  /// Says what this is, what every machine it watches runs and what each block says of itself.
  void _showAbout() =>
      showAbout(context, version: _version, machines: widget.services.machines, blocksAbout: _blocks?.about);

  /// What a person does to start work, asking this window through what it is given.
  StartForm get _startForm => StartForm(
    machines: widget.services.machines,
    starting: widget.services.starting,
    startingAgents: _startingAgents,
    signInsNeeded: _signInsNeeded,
    signInsAfterAFailedStart: _wiring.starts.signInsAfterAFailedStart,
    actions: _machineActions,
    terminals: _startTerminals,
    operations: widget.services.operations,
    shell: widget.services.shell,
    toolsFor: _wiring.watch.toolsFor,
    notWatchedYet: _notWatchedYet,
    say: _say,
    waitWhyNot: _waitWhyNot,
    startInDefault: _startInDefault,
    takesNoWork: _takesNoWork,
    pickAtAForge: (machine) =>
        pickAnAddressAtAForge(context, machine: machine, fleet: widget.services.machines.watching(machine)),
    begin: (machine) => _wiring.starts.begin(machine),
    showForm: (place) => showTheStartForm(
      context,
      widget.services.starting,
      place,
      machines: widget.services.machines,
      startVm: (machine) => unawaited(changeThisComputersVm(context, widget.services, machine, start: true)),
    ),
    showAgents: (starting, {required onLogIn, required onStoreTheMissing}) =>
        openStartAgents(context, starting: starting, onLogIn: onLogIn, onStoreTheMissing: onStoreTheMissing),
    installAnAgent: _installAnAgent,
    open: () => mounted,
  );

  /// Asks which agent to install on [machine] and installs it; its page and the start form then read its agents again.
  Future<void> _installAnAgent(Machine machine) async {
    await _wiring.watch.readMachineSection(machine, MachineSection.agents);
    if (!mounted) return;
    await installAnAgentOn(
      context,
      widget.services,
      machine: machine,
      inventory: _wiring.watch.toolsFor(machine).inventory,
      readAgain: () => _wiring.watch.readMachineSection(machine, MachineSection.agents),
    );
  }

  /// Opens the choices again of the start an operation ran, which failed.
  void _chooseAgain(String operation) {
    if (_wiring.starts.failedStarts[operation] case final failed?) {
      unawaited(_startForm.openAgain(failed.machine, failed.pressed, failed.refusal));
    }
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
    bool namesFirst = false,
  }) => _workActions.startWorkIn(
    name,
    repository: repository,
    notes: notes,
    namesFirst: namesFirst,
    say: _say,
    notWatchedYet: _notWatchedYet,
    waitWhyNot: _waitWhyNot,
    stillThere: () => mounted,
    offerWhatTheHostHas: (project) => _startTerminals.offerWhatTheHostHas(project),
    offerToStart: () => _startForm.offerToStart(),
  );

  /// The use cases of work on the machine acted on, asking this window.
  WorkActions get _workActions =>
      WorkActions(machines: widget.services.machines, shell: widget.services.shell, starting: widget.services.starting);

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
          stillWorking: stillWorking,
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

  /// What a person does with running work, asking and showing through this window.
  RunningWork get _runningWork => RunningWork(
    machines: widget.services.machines,
    shell: widget.services.shell,
    gate: widget.services.gate,
    narrowing: widget.services.narrowing,
    widening: widget.services.widening,
    handing: _handing,
    handIns: _handIns,
    takingOut: _takingOut,
    askWhichFileToTakeOut: (task, backend, download) => chooseAFileToTakeOut(
      context,
      task: task.shown,
      reads: ({path, hidden = false, from, left}) =>
          (backend as GivesFilesOut).filesOf(task.name, path: path, hidden: hidden, from: from, left: left),
      limit: task.takeOutLimit,
      begin: download.begin,
      giveUp: download.giveUp,
    ),
    chooseWhereToSave: _blockFrame.chooseSavePlace,
    notWatchedYet: _notWatchedYet,
    open: () => mounted,
    pickAFile: widget.services.pickAFile,
    askHowToEnforce: (task) async =>
        (await askHowToEnforce(context, task: task.shown, now: task.clearance, protection: _protectionOf(task)))?.name,
    whatEnforcementDid: whatEnforcementDid,
    openTheChat: (machine, task) => unawaited(_openChat(machine, task.project, task.conversation!)),
    showPeers: ({required backend, required task, required mailboxes, required sameProject, required called}) =>
        showPeers(
          context,
          backend: backend,
          task: task,
          mailboxes: mailboxes,
          sameProject: sameProject,
          called: called,
          protection: _protectionOf(task),
        ),
    askWhichFileToTakeBack: (task, files) =>
        askWhichFileToTakeBack(context, task, files, protection: _protectionOf(task)),
    askWordsForTheInbox: (task) => askWordsForTheInbox(context, task, protection: _protectionOf(task)),
    showNarrowing: (narrowing, {required onConsider, required onApply}) => openNarrowing(
      context,
      narrowing: narrowing,
      onConsider: onConsider,
      onApply: onApply,
      protection: _protectionOf(narrowing.task),
    ),
    showWidening: (widening, {required onConsider, required onApply}) => openWidening(
      context,
      widening: widening,
      onConsider: onConsider,
      onApply: onApply,
      protection: _protectionOf(widening.task),
    ),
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
    notWatchedYet: _notWatchedYet,
    say: _say,
    placeOwner: () => _machinePlaceOwner,
    askWhichBranch: (push, offered, first) => askWhichBranch(
      context,
      subject: push.subject,
      branches: offered?.branches ?? const <String>[],
      defaultBranch: offered?.defaultBranch,
      target: push.target,
      refused: widget.services.gate.refusedInTheCheckout?.branch,
      initialBranch: first.branch,
      branchSource: first.source,
      partlyRead: widget.services.gate.diffReadWords,
    ),
    askWhy: () => askWhyToDrop(context),
    open: () => mounted,
  );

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
    askCommand: ({required push, required commit, required machine, required command, required ask}) =>
        askToTryThePush(context, push: push, commit: commit, machine: machine, command: command, ask: ask),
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
          stillWorking,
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
          stillWorking: stillWorking,
          key: Key('terminal $key'),
        ),
    askToEnd: _askToEndTheTrial,
    notWatchedYet: _notWatchedYet,
    stillShows: _stillShows,
    open: () => mounted,
  );

  /// Says why the trial that stands is not used; answers whether to stop and remove it, offered only where [canEnd].
  Future<bool> _askToEndTheTrial(String words, {required bool canEnd}) =>
      askToEndTheTrial(context, words, canEnd: canEnd);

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

  /// Adds a further user to [machine], watched as a machine of its own with its own daemon, tasks and vault.
  Future<void> _addAUser(Machine machine) => _watchWhatIsAdded(() => _machineWays.addAUser(machine));

  /// The life of the daemons of the machines watched, asking this window through what it is given.
  DaemonLife get _daemonLife => DaemonLife(machines: widget.services.machines, operations: widget.services.operations);

  /// The wizard every way to add a machine opens.
  AddMachineOpener get _addMachine => AddMachineOpener(
    services: widget.services,
    hostRuns: _wiring.hostRuns,
    identity: _serverIdentity,
    token: _hostTokenSteps.step,
    onUnlock: _unlockThisComputer,
    record: (on, line, said) => recordOn(widget.services, on, line, said),
  );

  /// Asks for another machine to watch, or for this computer where [here] says so, starts watching it, and goes there.
  Future<void> _addAMachine({bool here = false, String? machineName, HostPreparation? startingOver}) =>
      _watchWhatIsAdded(
        () => _addMachine.open(context, here: here, machineName: machineName, startingOver: startingOver),
      );

  Future<void> _watchWhatIsAdded(Future<Machine?> Function() ask) => _daemonLife.addAMachine(
    ask: ask,
    stillHere: () => mounted,
    checkWhenShown: _checkWhenShown,
    openMachine: widget.services.shell.openMachine,
    // One that was not added has no page: what is watched under its name is another machine.
    say: (machine, words) =>
        widget.services.machines.all.contains(machine) ? _say(words, on: machine) : _sayEverywhere(words),
  );

  /// Has Porelo set up in the Lima VM of [machine], which is on the list already, and connects to it again.
  Future<void> _setUpTheVmOf(Machine machine) async {
    final set = await _addMachine.open(context, kept: machine);
    // One in Lima's own account takes the place of an entry that signs in as another one.
    if (set != null && machine.account.isNotEmpty) return _watchWhatIsAdded(() async => set);
    // Also after a wizard left: what ran in it may have set Porelo up.
    await _checkAgain(machine);
  }

  void _setUpInLima(Machine? kept) => unawaited(kept == null ? _addAMachine(here: true) : _setUpTheVmOf(kept));

  /// Asks which other account of the VM has the person's Porelo, of [kept] or, for null, of those found on this Mac.
  Future<void> _useAnotherAccount(Machine? kept) async {
    final machines = widget.services.machines;
    if (kept == null ? machines.porelosElsewhere.isEmpty : !machines.all.contains(kept)) return;
    final anew = await openOtherAccountDialog(context, machines: machines, instead: kept);
    if (mounted && anew) _setUpInLima(kept);
  }

  /// The machines listed when the list was last heard of.
  late List<Machine> _listedBefore = listedMachines(widget.services.machines);

  /// Leaves the page of a machine that went from the list: for the one that took its place, else for *My machines*. The
  /// page of a machine never listed, as an organization's host, stays.
  void _followTheList() {
    final before = _listedBefore;
    final now = _listedBefore = listedMachines(widget.services.machines);
    final shell = widget.services.shell;
    final shown = shell.itemMachine ?? shell.place.machine;
    bool named(Machine each) => each.name == shown?.name;
    if (shown == null || now.any(named) || !before.any(named)) return;
    final instead = now
        .where(
          (each) => !before.any((was) => was.name == each.name) && (each.isHere || each.socketPath == shown.socketPath),
        )
        .firstOrNull;
    if (instead != null) return shell.openMachine(instead);
    shell.goTo(Section.machines);
  }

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
    check: _wiring.watch.checkFirstTime,
  );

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
    widget.services.logs.open(
      tile.fleet.backend,
      task.name,
      taskLog,
      machine: tile.machine.name,
      formatted: true,
      earlierLines: hasPart(tile.fleet, MachinePart.earlierLines),
      called: () => tile.fleet.shownOf(task.name),
    );
    widget.services.shell.openLog(task.name, taskLog, machine: tile.machine.name, formatted: true);
  }

  /// Asks which log, then opens it; the task's own straight away where its machine lists none to choose from. Reading
  /// starts whether or not it stays on screen.
  Future<void> _askWhichLog(Task task) async {
    final fleet = _fleet;
    final machine = widget.services.machines.current.name;
    if (fleet == null) return _notWatchedYet();
    final log = hasPart(fleet, MachinePart.logList)
        ? await askWhichLog(
            context,
            task: task.shown,
            logs: fleet.backend.logsOf(task.name),
            protection: _protectionOf(task),
          )
        : taskLog;
    if (log == null || !mounted) return;
    widget.services.logs.open(
      fleet.backend,
      task.name,
      log,
      machine: machine,
      earlierLines: hasPart(fleet, MachinePart.earlierLines),
      called: () => fleet.shownOf(task.name),
    );
    widget.services.shell.openLog(task.name, log, machine: machine);
  }

  /// What the sign beside the name of [task] reads, on the machine acted on or [on]; null where no task is chosen.
  TaskProtection? _protectionOf(Task? task, {Machine? on}) {
    if (task == null) return null;
    final machine = on ?? widget.services.machines.current;
    return TaskProtection.named(task.name, fleet: widget.services.machines.watching(machine), machine: machine.name);
  }

  /// What the sign in the console's head reads.
  TaskProtection? _protectionOfConsole() {
    final panel = _console.panel;
    final machine = panel.machine;
    final shown = panel.task;
    if (machine == null || shown == null) return null;
    return TaskProtection.named(shown.name, fleet: widget.services.machines.watching(machine), machine: machine.name);
  }

  /// Asks before removing, then removes. The refusal, if there is one, arrives on its own.
  Future<void> _askToRemove(Task task) async {
    final fleet = _fleet;
    if (fleet == null) return _notWatchedYet();
    final agreed = await confirmRemove(
      context,
      task: task.shown,
      running: task.running,
      protection: _protectionOf(task),
    );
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
      confirm: (notice) => confirmRecreate(
        context,
        notice: notice,
        task: task.shown,
        helpers: task.helpers,
        hostFolder: task.hostFolder,
        machine: machine.isThisComputer ? 'this machine' : machine.name,
        protection: _protectionOf(task, on: machine),
      ),
      windowHere: () => mounted,
      openOperation: widget.services.shell.openOperation,
    );
  }

  /// Finds a command and opens its home.
  Future<void> _openFinder() => FinderRun(
    machines: widget.services.machines,
    shell: widget.services.shell,
    hostRuns: _wiring.hostRuns,
    machinePlaceOwner: () => _machinePlaceOwner,
    organization: () => _organization?.view?.name,
    commands: () => _commandBuilder.all(ofBlocks: true),
    ask: (commands) => showCommandFinder(context, commands),
    beforeNavigation: _blockNavigation.beforeNavigation,
    open: () => mounted,
  ).openFinder();

  void _openWork() =>
      _workActions.openWork(held: widget.services.held, handIns: _handIns, notWatchedYet: _notWatchedYet);

  @override
  Widget build(BuildContext context) {
    final commands = _commandBuilder.all().where((command) => command.visible).toList();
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
                if (command.available) onCommand(command.id, command.run);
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
                          child: _besideTheConsole(switch (widget.services.shell.section) {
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
                                  : _hostPage(_organizationHost!),
                            Section.projects => _projectsPage(),
                            Section.forges => _forgesPage(),
                            Section.organization =>
                              widget.services.shell.place.organizationSection == null
                                  ? _organizationsFacts(one: true)
                                  : _organizationPage(),
                            Section.forge => _forgePage(),
                            Section.machine || Section.project => ListenableBuilder(
                              listenable: _wiring.hostRuns,
                              builder: (context, _) => widget.services.shell.section == Section.project
                                  ? _machineArea()
                                  : switch (widget.services.shell.place.machineSection) {
                                      null => _machineFacts(),
                                      final MachineSection section => _machineSection(section),
                                    },
                            ),
                          }),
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

  /// [page] with the side panel beside it while one is open. The page stays the same child whether the panel is open or
  /// not, so nothing typed into it is lost; F6 on it moves the keyboard to the panel.
  Widget _besideTheConsole(Widget page) => ListenableBuilder(
    listenable: Listenable.merge(<Listenable>[_console.panel, widget.services.sessions]),
    builder: (context, _) => LayoutBuilder(
      builder: (context, room) {
        final panel = _console.panel;
        final place = panel.isOpen ? consolePanelPlace(panel.width, room.maxWidth) : null;
        final covers = place?.covers ?? false;
        return Stack(
          children: <Widget>[
            Positioned.fill(
              right: covers ? 0 : place?.width ?? 0,
              child: ExcludeFocus(
                excluding: covers,
                // Covered, the page is out of reach for a screen reader as for the keyboard.
                child: ExcludeSemantics(
                  excluding: covers,
                  child: Focus(
                    focusNode: _console.pageFocus,
                    onKeyEvent: (_, event) => _console.fromThePage(event),
                    child: page,
                  ),
                ),
              ),
            ),
            if (place != null)
              Positioned(
                top: 0,
                bottom: 0,
                right: 0,
                width: place.width,
                child: ConsolePanelView(
                  panel: panel,
                  width: place.width,
                  covers: place.covers,
                  session: _console.session,
                  backend: switch (panel.machine) {
                    final machine? => switch (widget.services.machines.watching(machine)) {
                      final fleet? when hasPart(fleet, MachinePart.earlierOutput) => fleet.backend,
                      _ => null,
                    },
                    null => null,
                  },
                  protection: _protectionOfConsole(),
                  terminalFocus: _console.terminalFocus,
                  onClose: _console.close,
                  onOpenTaskPage: _console.openOnTheTaskPage,
                  onToPage: _console.toThePage,
                ),
              ),
          ],
        );
      },
    ),
  );

  Widget _blockPage() =>
      _blocks?.page(widget.services.shell.place) ?? const Center(child: Text('This window has no such page.'));

  Widget _cardsPage() => switch (widget.services.identity) {
    final identity? => ListenableBuilder(
      listenable: widget.services.machines,
      builder: (context, _) {
        final organization = _organization;
        final lacksPorelo = widget.services.machines.all.any(widget.services.machines.lacksPorelo);
        return IdentityPage(
          model: identity,
          cardInWsl: !desk.isWindows || organization == null || (Machine.thisComputersDistribution ?? '').isEmpty
              ? null
              : () => _cardInWsl(Machine.thisComputersDistribution!, identity.core, organization),
          // On Windows the window reads its organization itself, whether or not the distribution has a Porelo.
          readsNoOrganization: () => organization?.noOrganization ?? false,
          chooseOrganization: organization == null || !(lacksPorelo || desk.isWindows)
              ? null
              : () => unawaited(_chooseMyOrganization(identity, organization)),
        );
      },
    ),
    // Only a window built without one, as in a test of another page: nothing here can read the key then.
    null => const Center(child: Text('Your key and card cannot be read in this window.')),
  };

  CardInWsl _cardInWsl(String distribution, Identity identity, Organization organization) => CardInWsl(
    distribution: distribution,
    there: (program, arguments, {inDirectory, environment = const {}, input}) {
      // Every answer of one press is the same distribution's.
      if (Machine.thisComputersDistribution != distribution) {
        throw const PoreloNotStarted('Another WSL distribution is this computer now. Open this page again.');
      }
      return widget.services.poreloHere(
        program,
        arguments,
        inDirectory: inDirectory,
        environment: environment,
        input: input,
      );
    },
    here: identity,
    organizationHere: () async {
      await askingForNoToken(organization.refresh);
      await organization.newestRead();
      if (organization.noOrganization) return null;
      if (organization.problem case final problem?) throw WorkspaceRefused(problem);
      return organization.view?.address ??
          (throw const WorkspaceRefused('Porelo cannot say which organization Windows reads.'));
    },
    choose: (address, {forgeAdapter}) async {
      var several = false;
      final words = await organization.write(OrganizationChange.chooseOrganization, {
        'address': address,
        'forgeAdapter': ?forgeAdapter,
      }, onRefused: (refused) => several = refused.reason == severalForgeAdapters);
      return words == null ? null : (words: words, severalAdapters: several);
    },
  );

  /// Has the person choose their organization, which takes their card over where their agent serves its key.
  Future<void> _chooseMyOrganization(IdentityModel identity, Organization organization) async {
    await chooseOrganizationAddress(context, organization);
    if (mounted && !identity.busy) await identity.load();
  }

  /// What moves the window to a place of the tree or to a section of a machine.
  late final TreePlace _treePlace = TreePlace(
    machines: widget.services.machines,
    shell: widget.services.shell,
    beforeNavigation: _blockNavigation.beforeNavigation,
    isPreparing: (name) => _wiring.hostRuns.preparing.any((run) => run.name == name),
    leaveDrawer: _leaveDrawer,
    leaveDetails: () {
      setState(() {
        _organizationHost = null;
        _organizationHostFrom = null;
      });
    },
    clearSearch: () => _workView.search.clear(),
    readMachineSection: _wiring.watch.readMachineSection,
    open: () => mounted,
  );

  /// Whether [machine] is one an organization's card names, so it has Machine Admins.
  bool _hasMachineAdmins(Machine machine) =>
      _onTheOrganizationsPage(machine) &&
      (_organization?.view?.hosts.any((host) => host.name == machine.hostCard!.name) ?? false);

  /// Whether [machine]'s page is its organization's page of it, as a machine an organization's card names is.
  bool _onTheOrganizationsPage(Machine machine) => machine.hostCard != null && _organization != null;

  /// The way back from one of [machine]'s sections: its machines, then the machine.
  List<LeafPathStep> _machineSectionPath(Machine machine) => [
    (label: 'My machines', go: () => _treePlace.choose(const ShellPlace(Section.machines), true)),
    (label: machine.name, go: () => widget.services.shell.openMachine(machine)),
  ];

  /// What puts a project on [machine], never on the current one, or null where this person puts none on it.
  Command? _putProjectHere(Machine machine) => putProjectHereCommand(
    machine: machine,
    organization: _organization,
    watched: () => widget.services.machines.watching(machine) != null,
    run: (organization, host) => unawaited(
      putAProjectOnHost(
        context,
        organization: organization,
        host: host,
        connections: _hostConnections,
        onGiveToken: _tokens.give,
      ),
    ),
  );

  /// Puts [repository] of [project] on [machine], that one alone.
  Future<void> _putRepositoryHere(Machine machine, String project, String repository) async {
    final (organization, host) = (_organization, machine.hostCard?.name);
    if (organization == null || host == null) return;
    await putProjectOnAMachine(
      context,
      organization: organization,
      project: project,
      host: host,
      repository: repository,
      stillTheMachine: () => isTheOrganizationsMachine(machine, _hostConnections),
      connections: _hostConnections,
      onGiveToken: _tokens.give,
    );
  }

  Widget _machineSection(MachineSection section) => MachineSectionPage(
    section: section,
    services: widget.services,
    toolsFor: _wiring.watch.toolsFor,
    readAt: _sectionReadAt,
    filters: _sectionFilters,
    organizationView: () => _organization?.view,
    organization: _organization,
    putProjectHere: _putProjectHere,
    pathOf: _machineSectionPath,
    opened: _opened,
    facts: _machineFacts,
    tasks: (machine) => _workArea(onlyMachine: machine),
    explainedLeaf: _explainedLeaf,
    toolPage: _machineToolPage,
    projectRows: (machine) => machineProjectRows(
      machine: machine,
      machines: widget.services.machines,
      onProject: (project) => _pageProject.open(machine, project, onMachine: true),
      organization: _organization,
      projectCommands: (project) => _commandBuilder.pageProjectCommands(machine, project),
      heard: (project) => _hostTokenSteps.heardFrom(machine)?.of(project.name),
      waits: (project) => _hostTokenSteps.waitWords(machine, project.name),
      takeOff: (project) => takeRepositoriesOffCommands(
        context,
        organization: _organization,
        host: machine.hostCard?.name,
        project: project.name,
      ),
    ),
    hasMachineAdmins: _hasMachineAdmins,
    onePage: _machineOnePage,
    consoleLine: _sshConsoleLine,
    onTryAgain: _tryTheSectionAgain,
  );

  /// Asks [fleet] to answer again, then reads [section] of [machine] anew while it is still watched.
  Future<void> _tryTheSectionAgain(Machine machine, MachineSection section, FleetModel fleet) async {
    // A lost connection is made anew: reading alone would leave the machine shown as not answering.
    await (fleet.reachability == Reachability.unreachable ? fleet.connect() : fleet.refresh());
    if (mounted && widget.services.machines.all.contains(machine)) {
      setState(() => _sectionRetries[machine] = (_sectionRetries[machine] ?? 0) + 1);
      await _wiring.watch.readMachineSection(machine, section);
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

  /// [machine]'s vault, as [fleet] and [tools] read it, with what can be done to it from its credentials.
  VaultPart _vaultPart(Machine machine, FleetModel fleet, MachineTools tools) => VaultPart(
    vault: tools.vault,
    commands: [
      for (final command in _commandBuilder.machineMenu(on: machine))
        if (command.id.startsWith('vault.') && command.id != 'vault.show') command,
    ],
    atTheMachine: sitsAtTheMachine(machine),
    showsDevices: hasPart(fleet, MachinePart.vaultDevices),
    // Only this computer's vault keeps hosts' identities; a host Porelo was taken off already is given up from here.
    hostRuns: machine.isThisComputer ? _wiring.hostRuns : null,
    onGiveUp: (host) => unawaited(_giveUpHost(host)),
    onRevoke: (slot) => unawaited(tools.run(() => tools.vault.devices.revoke(fleet.backend, slot))),
    onGrant: (credential) => unawaited(_grant(credential, on: machine)),
    highlight: widget.services.shell.highlight,
    onShown: widget.services.shell.shown,
  );

  final _groupOpeners = <(Machine, _Group), GroupOpener>{};
  final _destinationCards = <Machine, GlobalKey>{};
  final _sectionRetries = <Machine, int>{};
  final _sectionReadAt = <String, DateTime>{};
  final _sectionFilters = <String, TextEditingController>{};

  void _revealProviders(Machine machine) => _opensGroup(machine, _Group.providers).open();

  GroupOpener _opensGroup(Machine machine, _Group group) =>
      _groupOpeners.putIfAbsent((machine, group), GroupOpener.new);

  /// Carries one of this computer's credentials for [provider] to [machine]'s vault, porelo to porelo.
  Future<void> _carryCredential(Machine machine, MachineTools tools, Provider provider) => carryCredentialTo(
    context,
    machine: machine,
    tools: tools,
    provider: provider,
    machines: widget.services.machines,
    thisComputer: widget.services.thisComputer,
    stillWatching: () => mounted && _wiring.watch.stillWatching(machine, tools),
    notWatchedYet: () => _notWatchedYet(machine),
    signIn: (agent, label) => _signInTo(agent, label, machine, tools),
  );

  /// Opens the sign-in of [agent], called [label], on [machine], and reads its providers again once it is signed in.
  Future<void> _signInTo(String agent, String label, Machine machine, MachineTools tools) async {
    final backend = widget.services.machines.watching(machine)?.backend;
    if (backend == null) return _notWatchedYet(machine);
    final signedIn = await signInOver(
      context,
      _startTerminals.signInOn(SigningIn(), machine),
      backend,
      agent: agent,
      label: label,
      left: (words) {
        if (mounted) _say(words, on: machine);
      },
    );
    if (!signedIn || !mounted || !_wiring.watch.stillWatching(machine, tools)) return;
    // Said, since the dialog closes by itself, at once where the agent was signed in there already.
    _say('$label is signed in on ${machine.name}.', on: machine);
    await tools.run(() => tools.authentication.look(backend));
  }

  late final _providerImport = ProviderImport(
    machines: widget.services.machines,
    shell: widget.services.shell,
    stillWatching: _wiring.watch.stillWatching,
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
    vaultPart: () => _vaultPart(machine, fleet, tools),
    adapters: () => switch (_forgeRecords.kept[machine.name]) {
      KeptForges(standing: KeptStanding.read, :final adapters) => adapters,
      _ => null,
    },
    adaptersRead: _forgeRecords,
    destinationsKey: () => _destinationCards.putIfAbsent(machine, GlobalKey.new),
    opensAgents: _opensGroup(machine, _Group.agents),
    opensProviders: _opensGroup(machine, _Group.providers),
    readAgain: _sectionRetries[machine] ?? 0,
    keysAt: widget.services.machines.setup.sshDirectory,
    pick: widget.services.pickAFile,
    onAddConnection: () => unawaited(_addAConnection(on: machine)),
    onStoreInATerminal: () => unawaited(_machineActs.storeInATerminal(on: machine)),
    onSendAKey: ({String? file, String? pasted}) => _machineActs.sendAKey(file: file, pasted: pasted, on: machine),
    onInstallAgent: EntryWay.to(machine) == null ? null : () => unawaited(_installAnAgent(machine)),
    onRevealProviders: () => _revealProviders(machine),
    onImport: (agent, provider) =>
        unawaited(_providerImport.run(machine, tools, agent: agent, provider: provider.name)),
    onSignIn: (agent) =>
        unawaited(_signInTo(agent.name, agent.label.isEmpty ? agent.name : agent.label, machine, tools)),
    // What is carried comes out of this computer's own vault.
    onCarry: widget.services.machines.poreloIsInstalledHere
        ? (provider) => unawaited(_carryCredential(machine, tools, provider))
        : null,
    onCheckAgain: () => unawaited(_wiring.watch.readMachineSection(machine, MachineSection.health)),
    onReadInstallation: () => unawaited(_wiring.watch.readMachineSection(machine, MachineSection.installation)),
    person: desk.environment['USER'],
    onInstallationAct: EntryWay.to(machine) == null
        ? null
        : (action) => unawaited(_wiring.watch.planInstallation(machine, action)),
    onInstallationGo: (password) => unawaited(_wiring.watch.goInstallation(machine, password)),
    onRestartDistribution: () => unawaited(_restartDistribution(machine)),
  );

  /// Restarts [machine]'s WSL distribution after its own yes: everything running in it ends, and the next call into
  /// it starts it again.
  Future<void> _restartDistribution(Machine machine) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const Key('restart-distribution-question'),
        title: Text('Restart ${machine.distribution}?'),
        content: const Text('Everything running in the distribution ends now. It starts again with the next call.'),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Not now')),
          TextButton(
            key: const Key('restart-distribution-yes'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Restart it'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    await Wsl.runWslExe(<String>['--terminate', machine.distribution]);
  }

  Widget _machinesFacts() =>
      _opened() ??
      MachinesFacts(
        services: widget.services,
        hostRuns: _wiring.hostRuns,
        attention: _wiring.attention,
        commands: _commandBuilder.all(),
        inOrganization: _organization != null,
      );

  /// The page of [of], or of the machine the place names.
  Widget _machineFacts({Machine? of}) => MachineFacts(
    machine: _pageMachine(of ?? widget.services.shell.itemMachine ?? widget.services.machines.current),
    services: widget.services,
    hostRuns: _wiring.hostRuns,
    openedOver: _opened,
    preparationCommands: (run) => _commandBuilder.preparationCommands(run),
    toolsFor: _wiring.watch.toolsFor,
    readSection: _wiring.watch.readMachineSection,
    checkAgain: (machine) => unawaited(_checkAgain(machine)),
    readAt: _sectionReadAt,
    organizationName: () => _organization?.view?.name,
    onOrganizationsPage: _onTheOrganizationsPage,
    identityOffer: _serverIdentity.offer,
    commandsOf: (machine) => [
      ..._commandBuilder.machineMenu(on: machine),
      ...[_commandBuilder.machinePanic(machine)].servedBy(widget.services.machines.watching(machine)),
    ],
    onePage: _machineOnePage,
    onMyMachines: () => _treePlace.choose(const ShellPlace(Section.machines), true),
    onSetUpInWsl: () => unawaited(_addAMachine(here: true)),
    onLookAtItsKey: (machine) => unawaited(_lookAtItsKey(machine)),
    onSetUpInLima: _setUpInLima,
    onUseAnotherAccount: (kept) => unawaited(_useAnotherAccount(kept)),
    onOpen: (machine, section) => _treePlace.goToMachineSection(section, on: machine),
    onOpenTask: _openTaskOf,
    onStartWork: (machine) => unawaited(_newWork(on: machine)),
    onProjects: (machine) => _treePlace.goToMachineSection(MachineSection.projects, on: machine),
  );

  /// Reads everything the page of [machine] says again: its work, its vault and whether it can run work. One that is
  /// not connected is connected to first, and its page reads the rest once it answers.
  Future<void> _checkAgain(Machine machine) async {
    if (!mounted || !widget.services.machines.all.contains(machine)) return;
    final fleet = widget.services.machines.watching(machine);
    if (fleet == null) return _notWatchedYet(machine);
    if (fleet.reachability != Reachability.connected) return fleet.connect();
    await fleet.refresh();
    if (!mounted) return;
    await Future.wait([
      fleet.readCapabilities(),
      for (final section in const [MachineSection.credentials, MachineSection.health])
        _wiring.watch.readMachineSection(machine, section),
    ]);
  }

  /// Shows the key the Lima VM of [machine] answers with now, and takes it once the person says so.
  Future<void> _lookAtItsKey(Machine machine) async {
    final machines = widget.services.machines;
    try {
      final seen = await machines.lookAtItsKey(machine);
      if (!mounted || !machines.all.contains(machine)) return;
      // The VM itself may be back in the place of what answered for it.
      if (seen.key == machine.hostKey) return await machines.watching(machine)?.connect();
      final taken = await confirmAnotherKey(context, name: machine.vm, known: machine.hostKey, now: seen.key);
      if (!mounted || !taken) return;
      await machines.takeItsKey(seen);
    } on Exception catch (failed) {
      if (mounted) _say('The key of ${machine.vm} was not taken: $failed', on: machine);
    }
  }

  /// Opens [task], which runs or waits on [machine], under Work.
  void _openTaskOf(Machine machine, Task task) {
    if (!_blockNavigation.beforeNavigation(Section.work, () => _openTaskOf(machine, task))) return;
    final fleet = widget.services.machines.watching(machine);
    if (fleet == null) return _notWatchedYet(machine);
    widget.services.machines.select(machine);
    fleet
      ..selectProject(task.project)
      ..selectTask(task.name);
    widget.services.shell.goTo(Section.work);
    _openWork();
  }

  /// The page of the machine an organization's card names as [host], opened from the organization.
  Widget _hostPage(String host) =>
      switch (widget.services.machines.all.where((machine) => machine.hostCard?.name == host).firstOrNull) {
        final machine? => _machineFacts(of: machine),
        null => _machineOnePage(host),
      };

  List<Command> _organizationFactsCommands() => [
    ...organizationAddressCommands(context, _organization),
    if (_organization?.view == null) makeMyCardCommand(context, _organization),
    if (_organization case final organization?)
      Command(
        id: 'organization.refresh',
        // A read that ended for want of a token asks for it anew.
        label: organization.view?.staleWhy?.cause == noTokenGiven ? 'Try again' : 'Refresh',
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
    onPlace: _treePlace.choose,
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
    attention: _wiring.attention,
    forgeRecords: _forgeRecords,
    hostRuns: _wiring.hostRuns,
    workView: _workView,
    blocks: _blocks,
    organization: _organization,
    heldConnections: () => _heldConnections,
    watchedNames: () => _watchedNames,
    hasMachineAdmins: _hasMachineAdmins,
    projectList: () => _pageProject.list,
    onPlace: _treePlace.choose,
    onGo: _goToSection,
    onRefresh: () => unawaited(_wiring.refresh.refreshAll()),
  );

  void _goToSection(Section section) {
    if (!_blockNavigation.beforeNavigation(section, () => _goToSection(section))) return;
    _leaveDrawer();
    setState(() {
      _organizationHost = null;
      _organizationHostFrom = null;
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

  /// The person's own projects.
  Widget _projectsPage() => MyProjectsPage(
    services: widget.services,
    organization: _organization,
    opened: _opened,
    onProject: _pageProject.open,
    menuFor: (machine, project) => _commandBuilder.pageProjectCommands(machine, project),
  );

  /// How the work page was left, kept here so it stays while something takes its place.
  final WorkView _workView = WorkView();

  /// Every piece of work on every machine, or what is open over it.
  Widget _workArea({Machine? onlyMachine}) => WorkArea(
    services: widget.services,
    attention: _wiring.attention,
    workView: _workView,
    listFocus: _openedFocus,
    blockTasks: _wiring.blockTasks,
    opened: (on) => _opened(on: on),
    onLeaveSession: _leaveTheSessionWithItsPage,
    machineSectionPath: _machineSectionPath,
    onNewWork: (on) => unawaited(_newWork(on: on)),
    onChangeVm: (machine, start) => unawaited(changeThisComputersVm(context, widget.services, machine, start: start)),
    onAddMachine: () => unawaited(_addAMachine()),
    onOpenMachine: (machine) => _treePlace.choose(ShellPlace(Section.machine, machine: machine), false),
    tileActions: (tile) => _commandBuilder.tileActions(tile),
    onActOn: _actOn,
    onReadLog: _needsYouActs.readLogOf,
    onSignIn: _signInFromTheList,
    onUnlock: _unlockMachine,
    onlyMachine: onlyMachine,
  );

  /// Signs an agent in from a start's row; the start itself is begun again by the person.
  Future<bool> _signInFromTheList(Machine machine, String agent, String label) async {
    try {
      final signedIn = await _blockFrame.openSignIn(machine, agent, label);
      if (signedIn && mounted) _say('$label is signed in on ${machine.name}. Start the work again.', on: machine);
      return signedIn;
    } on BlockRefusal catch (refused) {
      if (mounted) _say(refused.words, on: machine);
      return false;
    }
  }

  /// Starts new work: the form opens at once, and where it runs is chosen there.
  Future<void> _newWork({Machine? on}) => _startForm.startNew(on: on);

  /// What a person does from the page of what needs them.
  late final _needsYouActs = NeedsYouActs(
    shell: widget.services.shell,
    attention: _wiring.attention,
    actOn: _actOn,
    enlargeConsole: _enlargeConsole,
    askWhichLog: _askWhichLog,
    openTheGate: _openTheGate,
    openHostRun: _openHostRun,
    preparingFor: (project) => _wiring.hostRuns.of(project),
    showHostToGive: (host) {
      setState(() {
        _organizationHostFrom = const ShellPlace(Section.attention);
        _organizationHost = host;
      });
    },
  );

  /// What needs a person. A tile leads to where its work lives.
  Widget _needsYou() => NeedsYouPage(
    onKeepIdentity: (host) => unawaited(_serverIdentity.keep(host)),
    services: widget.services,
    attention: _wiring.attention,
    organization: _organization,
    lead: _needsYouLead,
    listFocus: _openedFocus,
    forgeTokens: _forgeTokens,
    opened: _opened,
    unlockFor: _unlockFor,
    openVaultFor: _wiring.watch.openVaultForPullRequests,
    tileActions: (tile) => _commandBuilder.tileActions(tile),
    onGiveToken: _needsYouActs.giveToken,
    onOpenHost: _needsYouActs.openHost,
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
    if (widget.services.sessions.anyUnderRunning && !_runningIsShown) unawaited(widget.services.sessions.leave());
  }

  /// One machine: its title and menu, then its projects and work, then what it ran.
  Widget _machineArea() => MachineArea(
    services: widget.services,
    fleet: _fleet,
    opened: _opened,
    keepTheVaultButtonTrue: _machineActs.keepTheVaultButtonTrue,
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
  late final PageProject _pageProject = PageProject(
    machines: widget.services.machines,
    shell: widget.services.shell,
    pageMachine: _pageMachine,
    originOf: (machine, project) => projectOrigin(machine, project, _organization),
    organization: () => _organization?.view?.name,
    goTo: (place) => _treePlace.choose(place, false),
  );

  /// The model of the machine [backend] reaches, or null where it is watched no more.
  FleetModel? _fleetOn(FleetBackend backend) => widget.services.machines.all
      .map(widget.services.machines.watching)
      .nonNulls
      .where((each) => identical(each.backend, backend))
      .firstOrNull;

  /// What `default` holds on each machine, and taking a repository out of it.
  late final _defaultProject = DefaultProject(
    machines: widget.services.machines,
    shell: widget.services.shell,
    takeOut: (backend, machine, repository) async =>
        (await takeOutOfDefault(backend, machine, repository, called: _fleetOn(backend)?.shownOf)).words,
    say: _say,
    notWatchedYet: _notWatchedYet,
    changed: () => setState(() {}),
    open: () => mounted,
  );

  Machine _pageMachine(Machine machine) =>
      widget.services.machines.all
          .where((watched) => watched.name == machine.name && watched.socketPath == machine.socketPath)
          .firstOrNull ??
      machine;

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

  /// Opens this computer's vault; null where it has no Porelo, and so no vault.
  Future<void> Function()? get _unlockThisComputer =>
      widget.services.machines.poreloIsInstalledHere ? () => _unlockMachine(Machine.local()) : null;

  /// What the window says and does about the forge token of an organization's servers.
  late final HostTokenSteps _hostTokenSteps = HostTokenSteps(
    services: widget.services,
    hostRuns: _wiring.hostRuns,
    readsOrganization: () => _organization != null,
    organizationView: () => _organization?.view,
    hostConnections: () => _hostConnections,
    onOrganizationsPage: _onTheOrganizationsPage,
    connect: _connectHost,
    hostTokens: () => _hostTokens,
    declaredRunning: (host) => _declaredHandOn.running(host),
    busy: (host) => _tokens.busy(host),
    give: (host) => _tokens.give(host),
    showPage: (step, {required host, required forge}) => showHostTokenPage(
      context,
      step,
      host: host,
      forge: forge,
      stillHere: () => mounted,
      onUnlock: _unlockThisComputer,
    ),
    feedInATerminal: () => feedTokenInATerminal(context, open: widget.services.sessions.openTerminal),
    open: () => mounted,
  );

  /// Gives a machine the token once at a time, wherever asked from; a given token has the machine asked again by the
  /// token's step, which every page showing it hears.
  late final TokenGiving _tokens = TokenGiving(_hostTokenSteps.giveHostTokenNow);

  /// The token this computer's Porelo-Vault declares, handed on by itself where a host this person administers waits
  /// for it for a project, once per wait.
  late final _declaredHandOn = DeclaredHandOn((host) => _hostTokens.handOnDeclaredNow(host));

  /// What is handed to the organization's servers as a token, asking this window.
  OrganizationHostTokens get _hostTokens => OrganizationHostTokens(
    machines: widget.services.machines,
    organization: _organization,
    hostConnections: _hostConnections,
    tokens: _tokens,
    declaredHandOn: _declaredHandOn,
    stepFor: _hostTokenSteps.step,
  );

  /// Asks each connected machine its Machine Admin may ask how far it has come, once, and shows what it said.
  void _askHostsOnce() {
    final view = _organization?.view;
    if (view != null) _hostConnections?.askOnce(view);
    if (mounted) setState(() {});
  }

  /// Why work cannot start in [project] on [machine] while it waits, or null: none where the machine has taken some
  /// of it, whose rows each say whether work starts in them.
  String? _waitWhyNot(Machine machine, String project) =>
      _onTheOrganizationsPage(machine) && _takesNoWork(machine, project)
      ? waitsWhyNot(host: machine.hostCard!.name, project: project, waits: _hostTokenSteps.waitWords(machine, project))
      : null;

  /// Whether [project] waits on [machine] with nothing of it taken there, so no work starts in it at all.
  bool _takesNoWork(Machine machine, String project) =>
      _hostTokenSteps.waitOn(machine, project)?.taken.isEmpty ?? false;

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
    ports: ProjectPagePorts(
      asListedNow: _hostTokenSteps.asListedNow,
      centralCommands: (machine, project, {required answering, heard}) =>
          _commandBuilder.centralCommands(machine, project, answering: answering, heard: heard),
      waitOn: _hostTokenSteps.waitOn,
      heardFrom: _hostTokenSteps.heardFrom,
      giveTokenFor: _hostTokenSteps.giveTokenFor,
      inDefaultOn: _defaultProject.on,
      takeOutOfDefault: _defaultProject.takeOutOfDefault,
      machineSectionPath: _machineSectionPath,
      goTo: (place) => _treePlace.choose(place, false),
      openPageMachine: _openPageMachine,
      openGeneralProject: _pageProject.openGeneral,
      openPageProject: _pageProject.open,
      syncTheUpstream: _projectActs.syncTheUpstream,
      showTheBackups: _showTheBackups,
      checkWorkCanStart: ({repository}) => _startForm.checkWorkCanStart(repository: repository),
      openEgress: _openEgress,
      startWork: ({repository}) => _startForm.startWork(repository: repository),
      tryAgain: (machine, fleet) => _tryTheSectionAgain(machine, MachineSection.projects, fleet),
      getting: _projectGetting,
      putHere: _putRepositoryHere,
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
    listOf: _pageProject.listOf,
    goTo: (place) => _treePlace.choose(place, false),
    shellMounted: () => mounted,
    pageProjectCommands: (machine, project) => _commandBuilder.pageProjectCommands(machine, project),
    projectPage: _projectPage,
    onOrganizationsPage: _onTheOrganizationsPage,
  );

  /// One server's one page, reached from either list: where a person stands and what they do there.
  /// Opens *Set up a machine* through the one guard every way to it shares, so quick clicks open one wizard.
  Future<void> _prepareOnce({String? machineName, HostPreparation? startingOver}) async {
    final access = _wiring.hostRuns.hostAccess;
    Future<void> open() => _openPrepare(machineName: machineName, startingOver: startingOver);
    return access == null ? open() : access.prepare(open);
  }

  Future<void> _openPrepare({String? machineName, HostPreparation? startingOver}) =>
      _addAMachine(machineName: machineName, startingOver: startingOver);

  /// Prepares the machine named, where this computer offers preparing at all.
  void Function(String)? get _prepareThisMachine =>
      _commandBuilder.all().any((command) => command.id == 'host.prepare' && command.visible)
      ? (host) => unawaited(_prepareOnce(machineName: host))
      : null;

  /// The preparation running on this computer for the organization's machine [host], as *My machines* lists it.
  HostPreparation? _preparingFor(String host) =>
      _wiring.hostRuns.preparing.where((run) => run.record.hostName == host).firstOrNull;

  ShellPlace _organizationDetailOrigin(ShellPlace? from, ShellPlace fallback) =>
      organizationDetailOrigin(from, fallback, _organization?.view?.name);

  List<LeafPathStep> _organizationDetailPath(ShellPlace? from, ShellPlace fallback, VoidCallback back) =>
      organizationDetailPath(
        from,
        fallback,
        back,
        organization: _organization?.view?.name,
        choose: (place, branch) => _treePlace.choose(place, branch),
      );

  void _backFromOrganizationHost() {
    final origin = _organizationDetailOrigin(_organizationHostFrom, const ShellPlace(Section.machines));
    _treePlace.choose(origin, false);
  }

  Widget _machineOnePage(
    String host, {
    WatchedMachine? watched,
    bool onlyAdmins = false,
    List<LeafPathStep>? path,
    String? explanationId,
    List<({String title, String words})>? explanation,
  }) => MachineOnePage(
    host: host,
    services: widget.services,
    hostRuns: _wiring.hostRuns,
    organization: _organization!,
    hostConnections: _hostConnections,
    keys: _keys,
    refresh: _wiring.refresh.organizationPageRefresh,
    defaultPath: () =>
        _organizationDetailPath(_organizationHostFrom, const ShellPlace(Section.machines), _backFromOrganizationHost),
    prepareThisMachine: () => _prepareThisMachine,
    preparing: _preparingFor,
    takeOff: (host) => _commandBuilder.takeOffCommand(host),
    preparationCommands: (run) => _commandBuilder.preparationCommands(run),
    onGiveToken: _tokens.give,
    onStartWork: _machinePageStart.start,
    onBack: _backFromOrganizationHost,
    watched: watched,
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
      takingOut: _takingOut,
      fileCommands: (machine, fleet, task) => [
        for (final command in _commandBuilder.tileActions(
          Tile(machine: machine, fleet: fleet, demand: Demand.unseen, task: task),
        ))
          if (command.id == 'work.handIn' || command.id == 'work.takeOut') command,
      ].servedBy(fleet),
      blockTasks: _wiring.blockTasks,
      focusNode: _openedFocus,
      runs: _wiring.starts.runs,
      signInsAfterAFailedStart: _wiring.starts.signInsAfterAFailedStart,
      chooseAgain: (id) => _wiring.starts.wasRefused(id) ? () => _chooseAgain(id) : null,
      tryAgain: (id) => _wiring.starts.canTryAgain(id) ? () => _chooseAgain(id) : null,
      notWatchedYet: _notWatchedYet,
      storeOnTheHost: (machine, missing) => _startTerminals.storeOnTheHost(machine, missing),
      restoreTheMirror: _restoreTheMirror,
      removeTheBackup: _removeTheBackup,
      look: (push, {on}) => _runningWork.look(push, on: on),
      approve: _pushApprovalActs.approve,
      approveAgain: _pushApprovalActs.approveAgain,
      reviewOf: (work, {on}) => _runningWork.reviewOf(work, on: on),
      reject: _pushApprovalActs.reject,
      fetchHere: _fetchHere,
      keepKey: _pushApprovalActs.keepKey,
      refusedKeyInATerminal: ({on}) => _runningWork.refusedKeyInATerminal(on: on),
      tryThePush: ({on}) => _pushTrials.tryThePush(on ?? widget.services.machines.current),
      openTheTrial: ({on}) => _pushTrials.openTheTrial(on ?? widget.services.machines.current),
      endTheTrial: ({on}) => _pushTrials.endTheTrial(on ?? widget.services.machines.current),
      restartCommand: (run) => _commandBuilder.restartCommand(run),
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
    if (PressBinding.page == _pageKind) PressBinding.page = null;
    _wiring.hostRuns.bringIdentity = null;
    // First: it removes its listeners from what this window holds before that is let go of below.
    _wiring.dispose();
    widget.services.blocks?.levelRefusals.removeListener(_levelRefusalsChanged);
    widget.services.machines.removeListener(_followTheList);
    _projectGetting.dispose();
    _optionsFocus.dispose();
    _firstChoiceFocus.dispose();
    _needsYouLead.dispose();
    _signInsNeeded.dispose();
    _forgeTokens.dispose();
    _forgeRecords.dispose();
    for (final tools in _wiring.watch.tools.values) {
      _wiring.watch.release(tools);
    }
    _wiring.watch.tools.clear();
    for (final opener in _groupOpeners.values) {
      opener.dispose();
    }
    _groupOpeners.clear();
    _destinationCards.clear();
    _sectionRetries.clear();
    for (final filter in _sectionFilters.values) {
      filter.dispose();
    }
    _sectionFilters.clear();
    _sectionReadAt.clear();
    _machineActs.vaultAskedFor.clear();
    _menuFocus.dispose();
    _declaredHandOn.dispose();
    _tokens.dispose();
    if (widget.services.hostConnections == null) _hostConnections?.dispose();
    _organization?.dispose();
    _centralReleases.dispose();
    _workView.dispose();
    _console.dispose();
    _openedFocus.dispose();
    _frameFocus.dispose();
    _handing.dispose();
    _takingOut.dispose();
    _handIns.dispose();
    _startingAgents.dispose();
    super.dispose();
  }
}

/// The groups of a machine's *Agents & providers* that a link opens.
enum _Group { agents, providers }
