import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/widgets.dart' show AppLifecycleListener, Listenable, VoidCallback;

import 'package:porelo_frontend/client.dart';

import '../wire/limit_factors.dart' show AccountSettings, machineSettings;
import 'account_settings_here.dart';
import 'agent_inventory.dart';
import 'agent_sign_in.dart';
import 'attention.dart';
import 'authentication.dart';
import 'block_host.dart' show BlockFrame;
import 'block_panels.dart';
import 'block_tasks.dart';
import 'block_window.dart';
import 'central_release.dart';
import 'connections.dart';
import 'daemon_life.dart';
import 'declared_hand_on.dart';
import 'device_key.dart';
import 'fleet_backend.dart' show KeepsHostIdentities;
import 'fleet_model.dart';
import 'forge_records.dart';
import 'host_access.dart';
import 'host_readiness.dart';
import 'host_runs.dart';
import 'homeserver_forwards.dart';
import 'identity.dart' show IdentityModel;
import 'machine_tools.dart';
import 'machine_watch.dart';
import 'machines.dart';
import 'notifications.dart';
import 'operations.dart';
import 'organization_source.dart';
import 'plan_chat.dart';
import 'porelo_organization_source.dart';
import 'session.dart';
import 'settings.dart';
import 'shell_model.dart';
import 'start_refusals.dart' show SignInsNeeded;
import 'start_run.dart';
import 'start_work.dart';
import 'token_giving.dart';
import 'vault.dart';
import 'window_refresh.dart';

/// What the window wires when it opens and lets go of when it closes: the controllers it builds once, the listeners it
/// adds to what it was given and to what it holds, and the hooks it sets on them.
///
/// Built once and [start]ed once by the window, and [dispose]d once: every listener added through it is removed, in the
/// reverse order it was added, as the same function from the same notifier; every hook it set is cleared where it is
/// still the one set here. Whatever the window reads when a port is called it reads then: the ports are functions.
class ShellWiring {
  /// Constructor taking what the window was given and the ports it acts through.
  ShellWiring({
    required this.machines,
    required this.shell,
    required this.settings,
    required this.operations,
    required this.starting,
    required this.sessions,
    required this.notifications,
    required this.vault,
    required this.connections,
    required this.inventory,
    required this.authentication,
    required this.readiness,
    required this.hostAccess,
    required this.blocks,
    required this.organizationSource,
    required this.keys,
    required this.refreshSeconds,
    required this.identity,
    required this.readHostAccessAgain,
    required this.identities,
    required this.organization,
    required this.hostConnections,
    required this.forgeRecords,
    required this.forgeTrustQuietly,
    required this.centralReleases,
    required this.declaredHandOn,
    required this.tokens,
    required this.signInsNeeded,
    required this.sectionReadAt,
    required this.workView,
    required this.railChanges,
    required this.blockAbout,
    required this.hasBlocks,
    required this.readBlocks,
    required this.frame,
    required this.beforeNavigation,
    required this.blockAbove,
    required this.openBlockRows,
    required this.revealTheBlocksRow,
    required this.blocksSaid,
    required this.prepareForgeWrite,
    required this.confirmForgeHost,
    required this.askForgeToken,
    required this.sayTheSettingsWereDropped,
    required this.afterWrite,
    required this.listedOn,
    required this.handOnDeclaredTokens,
    required this.askHostsOnce,
    required this.homeserversChanged,
    required this.storeMissingForgeTokens,
    required this.leaveSignIns,
    required this.forgetPages,
    required this.dropOriginsNotOf,
    required this.leaveMachines,
    required this.daemonLife,
    required this.goToHealth,
    required this.unlock,
    required this.actedOn,
    required this.toolMachine,
    required this.signInOn,
    required this.startRefusedLate,
    required this.onReady,
    required this.say,
    required this.openNeedsYou,
    required this.moveKeyboard,
    required this.leaveTheSessionWithItsPage,
    required this.letGo,
    required this.notWatchedYet,
    required this.changed,
    required this.afterTheFrame,
    required this.open,
  });

  /// Every machine being watched, and which one is being acted on.
  final Machines machines;

  /// Where the window is and what is open.
  final ShellModel shell;

  /// How the interface looks and works.
  final Settings settings;

  /// What this session has run.
  final Operations operations;

  /// Starting work.
  final StartWork starting;

  /// The shells open inside running work.
  final Sessions sessions;

  /// What is told to somebody not looking at the window.
  final Notifications notifications;

  /// What the vault holds, as the window was given it.
  final Vault vault;

  /// How a machine connects out, as the window was given it.
  final Connections connections;

  /// The agents installed, as the window was given them.
  final AgentInventory inventory;

  /// What the machine can authenticate against, as the window was given it.
  final Authentication authentication;

  /// Whether the machine can run anything, as the window was given it.
  final HostReadiness readiness;

  /// Who may prepare a host, where the window was given that.
  final HostAccess? hostAccess;

  /// The building blocks compiled in, absent in a window without any.
  final BlockWindow? blocks;

  /// Where the organization is read and changed, absent while the window reads none.
  final OrganizationSource? organizationSource;

  /// This device's keys, read when asked.
  final DeviceKeyStore Function() keys;

  /// How often everything is asked again, read when asked.
  final int Function() refreshSeconds;

  /// The local card, read when asked.
  final IdentityModel? Function() identity;

  /// Asks who may prepare a host again.
  final Future<void> Function() readHostAccessAgain;

  /// This computer's own daemon, asked afresh for each run that keeps a host's identity.
  final Future<KeepsHostIdentities> Function() identities;

  /// The organization the window reads, absent while it reads none.
  final Organization? Function() organization;

  /// The connections to the organization's hosts, absent while the window reads no organization.
  final HostConnections? Function() hostConnections;

  /// The forges the watched machines serve.
  final ForgeRecords Function() forgeRecords;

  /// Runs the reads given without asking the person to trust a forge's key.
  final Future<void> Function(Future<void> Function() reads) forgeTrustQuietly;

  /// The host `main`s brought to central.
  final CentralReleases centralReleases;

  /// The declared token handed on by itself.
  final DeclaredHandOn Function() declaredHandOn;

  /// Giving a machine the token, once at a time.
  final TokenGiving Function() tokens;

  /// The sign-ins a start was refused for.
  final SignInsNeeded signInsNeeded;

  /// When each section of a machine was read.
  final Map<String, DateTime> sectionReadAt;

  /// How the work page was left.
  final Listenable workView;

  /// What changes the blocks' rows, absent in a window without blocks.
  final Listenable? Function() railChanges;

  /// What changes what the blocks say of themselves, absent in a window without blocks.
  final Listenable? Function() blockAbout;

  /// Whether the window has blocks.
  final bool Function() hasBlocks;

  /// Asks the blocks again.
  final VoidCallback readBlocks;

  /// The frame on screen, given to every block.
  final BlockFrame Function() frame;

  /// Asks the block whose page is shown before anything else takes its place.
  final bool Function(Section destination, VoidCallback resume, {String? block}) beforeNavigation;

  /// The place a block's place stands under.
  final ShellPlace? Function(ShellPlace place) blockAbove;

  /// Opens the rows the blocks open at the start.
  final VoidCallback openBlockRows;

  /// Unfolds what a block's place newly opened stands under.
  final VoidCallback revealTheBlocksRow;

  /// Draws what the blocks say of themselves again.
  final VoidCallback blocksSaid;

  /// Prepares this computer's vault for a write that needs the central forge's token.
  final Future<void> Function(String repository, {String? forgeAdapter}) prepareForgeWrite;

  /// Asks the person whether to trust a forge's key.
  final Future<bool> Function(String host) confirmForgeHost;

  /// Has a read of the organization or a write to it ask the person for the forge's token in a terminal.
  final AskForgeToken askForgeToken;

  /// Says, once, that the settings from before were dropped; absent where they were not.
  final VoidCallback? sayTheSettingsWereDropped;

  /// What the window does after each change the organization's store took.
  final void Function(OrganizationChange change, Map<String, String> input) afterWrite;

  /// What a host's Porelo lists of its projects and when.
  final ({List<Project> projects, DateTime at})? Function(String host) listedOn;

  /// Hands the declared token on to each host heard waiting for it.
  final VoidCallback handOnDeclaredTokens;

  /// Asks each connected host how far it has come, once.
  final VoidCallback askHostsOnce;

  /// Draws again what the organization, the hosts and the forwards say.
  final VoidCallback homeserversChanged;

  /// Stores the forge tokens hosts say are missing.
  final VoidCallback storeMissingForgeTokens;

  /// Leaves the sign-ins of machines no longer watched.
  final VoidCallback leaveSignIns;

  /// Forgets what the pages kept of a machine no longer watched.
  final void Function(Machine machine) forgetPages;

  /// Forgets what a detail page was opened from where it is not the organization named.
  final void Function(String? name) dropOriginsNotOf;

  /// Forgets the organization's host page open.
  final VoidCallback leaveMachines;

  /// The life of the watched machines' daemons.
  final DaemonLife Function() daemonLife;

  /// Shows the health of the machine shown.
  final VoidCallback goToHealth;

  /// Opens a machine's vault.
  final Future<void> Function(Machine machine) unlock;

  /// What is on the machine acted on.
  final FleetModel? Function() actedOn;

  /// The machine whose tools are shown.
  final Machine Function() toolMachine;

  /// Puts a sign-in on a machine, with its terminal there.
  final SigningIn Function(SigningIn signIn, Machine machine) signInOn;

  /// What follows a start the machine refused once it fetched its repositories, by its operation.
  final void Function(String operation) startRefusedLate;

  /// What follows a server just prepared.
  final Future<void> Function(String host) onReady;

  /// Says words in the status line of a machine.
  final void Function(String words, {Machine? on}) say;

  /// Opens Needs you at a row.
  final void Function(String row) openNeedsYou;

  /// Gives the keyboard to what holds it now.
  final VoidCallback moveKeyboard;

  /// Leaves a session whose page is no longer shown.
  final VoidCallback leaveTheSessionWithItsPage;

  /// Asked when the window is to close.
  final Future<AppExitResponse> Function() letGo;

  /// Says nothing was done on a machine not watched yet.
  final void Function(Machine machine) notWatchedYet;

  /// Draws the window again.
  final VoidCallback changed;

  /// Runs once the frame is drawn.
  final void Function(void Function() run) afterTheFrame;

  /// Whether the window is still open.
  final bool Function() open;

  /// What the window keeps of the machines it watches.
  late final MachineWatch watch;

  /// Asking every machine and the rest again.
  late final WindowRefresh refresh;

  /// The unattended runs and the sign-ins offered after a failed start.
  late final StartRun starts;

  /// The preparations of the organization's servers.
  late final HostRuns hostRuns;

  /// What needs the person.
  late final Attention attention;

  /// The homeservers of the machines whose chats were opened from here.
  late final HomeserverForwards homeservers;

  /// Opens a chat of a machine in the person's own client.
  late final PlanChats planChats = PlanChats(machines: machines, settings: settings, forwards: homeservers);

  /// The blocks' panels, absent in a window without blocks.
  late final BlockPanels? blockPanels;

  /// What the blocks say of tasks, absent in a window without blocks.
  late final BlockTasks? blockTasks;

  late final AppLifecycleListener _leaving;

  /// What [dispose] undoes, in the order it was done.
  final _undo = <VoidCallback>[];

  void _listen(Listenable? on, VoidCallback listener) {
    if (on == null) return;
    on.addListener(listener);
    _undo.add(() => on.removeListener(listener));
  }

  void _hook<T extends Object>(T set, T? Function() read, void Function(T? to) write) {
    write(set);
    _undo.add(() {
      if (identical(read(), set)) write(null);
    });
  }

  bool _settingsAsked = false;

  /// Asks once for this account's settings where no daemon of this computer gives them, and again at a refresh: one
  /// that is not there, or one that does not answer and never gave them. What waits for the daemon's limits goes on
  /// waiting for one that may still answer.
  void _readSettingsHere() {
    if (_settingsAsked) return;
    final none = machines.all.any(machines.lacksPorelo);
    if (!none && !machines.all.any(_keepsItsSettingsBack)) return;
    _settingsAsked = true;
    final read = readAccountSettingsHere().whenComplete(() => _settingsReadHere = machineSettings.of(null));
    unawaited(none ? read.whenComplete(machines.settingsAskedWithoutPorelo) : read);
  }

  /// What the last read without a daemon kept, which a refresh reads again; what a daemon gave stands.
  AccountSettings? _settingsReadHere;

  bool _keepsItsSettingsBack(Machine machine) =>
      machine.isThisComputer &&
      machines.watching(machine)?.reachability == Reachability.unreachable &&
      (!machineSettings.gave(machine.name) || identical(machineSettings.of(machine.name), _settingsReadHere));

  bool? _poreloWasHere;

  /// Reads the identities kept here again once it is known that this computer has a Porelo, or has none.
  void _identitiesFollowPorelo() {
    final here = machines.poreloIsInstalledHere;
    if (here == _poreloWasHere) return;
    _poreloWasHere = here;
    unawaited(hostRuns.readIdentitiesHere());
  }

  /// Builds the controllers and adds the listeners and hooks, in the order the window needs them.
  void start() {
    watch = MachineWatch(
      machines: machines,
      shell: shell,
      keys: keys,
      homeserversChanged: homeserversChanged,
      centralReleases: centralReleases,
      leaveSignIns: leaveSignIns,
      forgetPages: forgetPages,
      sectionReadAt: sectionReadAt,
      identitiesHere: () => hostRuns.identitiesHere,
      readIdentitiesHere: () => hostRuns.readIdentitiesHere(),
      hostConnections: hostConnections,
      organization: organization,
      dropOriginsNotOf: dropOriginsNotOf,
      leaveMachines: leaveMachines,
      changed: changed,
      afterTheFrame: afterTheFrame,
      daemonLife: daemonLife,
      goToHealth: goToHealth,
      notWatchedYet: notWatchedYet,
      unlock: unlock,
      open: open,
    );
    refresh = WindowRefresh(
      machines: machines,
      shell: shell,
      refreshSeconds: refreshSeconds,
      quietly: forgeTrustQuietly,
      identity: identity,
      refreshOrganization: () async => organization()?.refresh(),
      askHostsAgain: () {
        if (organization()?.view case final view?) hostConnections()?.askOnce(view, again: true);
      },
      askForgeRecordsAgain: () => forgeRecords().askAgain(),
      readBlocks: readBlocks,
      readIdentitiesHere: () {
        unawaited(hostRuns.readIdentitiesHere());
        unawaited(machines.lookForThisComputer());
        _settingsAsked = false;
        _readSettingsHere();
      },
      readHostAccessAgain: readHostAccessAgain,
      actedOn: actedOn,
      toolMachine: toolMachine,
      toolsFor: watch.toolsFor,
      changed: changed,
      open: open,
    );
    starts = StartRun(
      machines: machines,
      operations: operations,
      starting: starting,
      shell: shell,
      signInOn: signInOn,
      notWatchedYet: notWatchedYet,
      refusedLate: startRefusedLate,
      changed: changed,
      open: open,
    );
    _keepTheToolsGiven();
    _undo.add(machines.holdAutomaticRetries());
    shell.initializeNavigation(machines.current);
    _listen(shell, watch.followTreeTool);
    _hook(beforeNavigation, () => shell.beforeNavigation, (to) => shell.beforeNavigation = to);
    if (blocks case final blocks?) {
      final mine = blocks.frame = frame();
      // Another shell over the same blocks may have given its own frame since: that one stays.
      _undo.add(() {
        if (identical(blocks.frame, mine)) blocks.frame = null;
      });
    }
    _listen(railChanges(), openBlockRows);
    if (hasBlocks()) _listen(shell, revealTheBlocksRow);
    _listen(blockAbout(), blocksSaid);
    // Not while this frame is built: whoever follows the model may stand above it.
    afterTheFrame(openBlockRows);
    _hook(blockAbove, () => shell.blockAbove, (to) => shell.blockAbove = to);
    _listen(shell, watch.checkOrganizationPlace);
    _listen(organization(), watch.checkOrganizationPlace);
    watch.observed = machines.current;
    _listen(machines, _readSettingsHere);
    _readSettingsHere();
    _listen(machines, watch.machineChanged);
    final records = forgeRecords();
    _listen(machines, records.look);
    // A machine whose list was read before this window was wired says nothing more of it.
    records.look();
    if (organizationSource case final PoreloOrganizationSource source) {
      _hook(prepareForgeWrite, () => source.prepareForgeWrite, (to) => source.prepareForgeWrite = to);
      _hook(confirmForgeHost, () => source.confirmForgeHost, (to) => source.confirmForgeHost = to);
      _hook(askForgeToken, () => source.askForgeToken, (to) => source.askForgeToken = to);
    }
    if (identity()?.core case final core?) {
      _hook(askForgeToken, () => core.askForgeToken, (to) => core.askForgeToken = to);
    }
    sayTheSettingsWereDropped?.call();
    hostRuns = HostRuns(
      machines,
      hostAccess: hostAccess,
      onReady: onReady,
      say: say,
      identities: identities,
      poreloHere: () => machines.poreloIsInstalledHere,
    );
    // What the finder offers to give up is known from the start, not only once the credentials were shown.
    _identitiesFollowPorelo();
    _listen(machines, _identitiesFollowPorelo);
    // A read of the organization or the proven identity changes what a host admin is offered at once.
    _listen(hostAccess, homeserversChanged);
    _startAttention();
    final read = organization();
    final hosts = hostConnections();
    if (read != null) {
      attention.watchOrganization(read, hosts);
      // *Needs you* may be the first place looked at, and says nothing of an organization not read.
      unawaited(askingForNoToken(read.refresh));
      // A person is never asked for the same token twice: what created the organization is the forge's access.
      _hook(afterWrite, () => read.afterWrite, (to) => read.afterWrite = to);
    }
    _listen(homeservers, homeserversChanged);
    _listen(read, homeserversChanged);
    // What a machine says of a project waiting for its token is said wherever the project is shown, asked once per
    // machine its Machine Admin is connected to.
    _listen(read, askHostsOnce);
    _listen(hosts, askHostsOnce);
    final handOn = declaredHandOn();
    if (hosts != null) {
      _hook(listedOn, () => hosts.listedOn, (to) => hosts.listedOn = to);
      // What a host says it waits for is heard through its connection; the organization says whose host it is.
      _listen(hosts, handOnDeclaredTokens);
      _listen(read, handOnDeclaredTokens);
      final forWaits = handOn.forWaits;
      hosts
        ..handOnDeclared = forWaits
        ..handOnStage = handOn.stageOf
        ..handOnChanges = handOn;
      _undo.add(() {
        if (hosts.handOnDeclared != forWaits) return;
        hosts
          ..handOnDeclared = null
          ..handOnStage = null
          ..handOnChanges = null;
      });
    } else {
      _listen(read, handOnDeclaredTokens);
    }
    _listen(handOn, homeserversChanged);
    _listen(tokens(), homeserversChanged);
    _listen(centralReleases, homeserversChanged);
    if (read?.view case final view?) hosts?.askOnce(view);
    // What was joined before is reachable again from the start, at the same port.
    unawaited(homeservers.restore(machines));
    // Closing the window is how the interface ends, so the forwards it raised end with it.
    _leaving = AppLifecycleListener(onExitRequested: letGo);
    _listen(shell, moveKeyboard);
    _listen(sessions, moveKeyboard);
    _listen(shell, leaveTheSessionWithItsPage);
    _listen(shell, _leaveTheSignInsWithTheirView);
    _listen(workView, leaveTheSessionWithItsPage);
    _listen(workView, moveKeyboard);
    _listen(settings, refresh.keepRefreshing);
    refresh.keepRefreshing();
    watch.followTreeTool();
  }

  /// Leaves the wait on the sign-in a failed start offered once its view is no longer open.
  void _leaveTheSignInsWithTheirView() => starts.leaveTheSignInsWithTheirView(say);

  /// Keeps the tools the window was given as the ones of the machine they were read of, where that is known: a
  /// recreated frame can receive observations already owned by a different machine.
  void _keepTheToolsGiven() {
    final given = MachineTools.existing(
      vault: vault,
      connections: connections,
      inventory: inventory,
      authentication: authentication,
      readiness: readiness,
    );
    final vaultOwner = vault.about;
    final connectionOwner = connections.machine;
    final suppliedOwner = vaultOwner.isNotEmpty ? vaultOwner : connectionOwner;
    final unread =
        vault.state == null &&
        !vault.busy &&
        vault.problem == null &&
        connections.all.isEmpty &&
        !connections.busy &&
        connections.problem == null &&
        !inventory.asked &&
        !inventory.busy &&
        inventory.problem == null &&
        authentication.answer == null &&
        !authentication.busy &&
        authentication.problem == null &&
        readiness.health == null &&
        !readiness.busy &&
        readiness.problem == null;
    final owner = suppliedOwner.isEmpty
        ? (unread ? machines.current : null)
        : machines.all.where((machine) => machine.name == suppliedOwner).firstOrNull;
    if (owner != null && (vaultOwner.isEmpty || connectionOwner.isEmpty || vaultOwner == connectionOwner)) {
      watch.tools[owner] = given;
    } else {
      // Only what the tools own themselves goes: the observations given stay the application's.
      given.dispose();
    }
  }

  /// Makes what needs the person, before the boards, which leave out what it marks seen, with the blocks' panels.
  void _startAttention() {
    attention = Attention(machines, settings, operations)
      ..agentsFor = ((machine) => watch.toolsFor(machine).inventory.agents)
      ..heldStartsFor = switch (blocks) {
        final blocks? => (machine) => blocks.heldStarts(machine.name),
        null => null,
      };
    final made = blocks?.blocks;
    final panels = blockPanels = made == null ? null : BlockPanels(made);
    blockTasks = made == null || panels == null ? null : BlockTasks(made, panels);
    if (panels != null) _undo.add(notifications.watchBlockPanels(panels, open: openNeedsYou));
    attention
      ..blockPanels = blockPanels
      ..blockTasks = blockTasks
      ..hostRuns = hostRuns
      ..signInsNeeded = signInsNeeded;
    _listen(attention, storeMissingForgeTokens);
    _listen(attention, _nameTheAgents);
    _listen(blocks?.heldChanged, attention.askedAnew);
    homeservers = HomeserverForwards(settings);
    // One that cannot be raised is said under Needs you.
    attention.homeservers = homeservers;
  }

  /// The machines asked for their agents' names since they last connected.
  final _namesAsked = <Machine>{};
  bool _disposed = false;

  /// Asks a machine that shows a task, a start or a message what its agents are called, once for each connection: the
  /// rows call them so. Until it answers, and where it cannot, they keep the agent's own word.
  void _nameTheAgents() {
    _namesAsked.removeWhere((machine) => machines.watching(machine)?.reachability != Reachability.connected);
    for (final machine in machines.all) {
      final fleet = machines.watching(machine);
      if (fleet == null || fleet.reachability != Reachability.connected) continue;
      if (fleet.tasks.isEmpty && (fleet.starts ?? const []).isEmpty && fleet.mailboxes.waiting.isEmpty) continue;
      final tools = watch.toolsFor(machine);
      final inventory = tools.inventory;
      final read = inventory.asked && inventory.problem == null;
      // The page of the agents reads them itself.
      final asks = !read && !inventory.busy && _namesAsked.add(machine);
      // After this turn: the row may be drawn right now, and what it shows must not change meanwhile.
      scheduleMicrotask(() async {
        if (_disposed || tools.released) return;
        // Held while it is read: a machine forgotten meanwhile lets go of its tools only after.
        if (asks) await tools.run(() => inventory.load(fleet.backend));
        if (_disposed || !identical(machines.watching(machine), fleet)) return;
        fleet.nameAgents(inventory.agents);
        if (asks) attention.askedAnew();
      });
    }
  }

  /// Removes every listener and clears every hook, in the reverse order they were added, then lets go of what it built.
  void dispose() {
    _disposed = true;
    for (final undo in _undo.reversed) {
      undo();
    }
    _undo.clear();
    watch.dispose();
    attention.dispose();
    blockTasks?.dispose();
    blockPanels?.dispose();
    starts.dispose();
    refresh.dispose();
    _leaving.dispose();
    hostRuns.dispose();
    planChats.dispose();
    homeservers.dispose();
  }
}
