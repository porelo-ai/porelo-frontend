import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart' show SingleActivator;
import 'package:porelo_frontend/client.dart';

import 'agent_sign_in.dart';
import 'attention.dart';
import 'central_release.dart';
import 'commands.dart';
import 'connections.dart' show onTheMachine;
import 'desk.dart';
import 'fleet_model.dart';
import 'host_progress.dart' show HostProgress;
import 'host_runs.dart';
import 'machine_functions.dart';
import 'machine_ways.dart';
import 'machines.dart';
import 'notifications.dart';
import 'operations.dart';
import 'organization_source.dart';
import 'settings.dart';
import 'shell_command_ports.dart';
import 'shell_model.dart';
import 'start_work.dart';
import 'unattended_run.dart';
import 'vault_unlock.dart';
import 'window_log.dart' show windowLogFile;

/// Builds the window's commands from what the shell reads and the flows [ports] forwards to, once per use: a command
/// reads what is true when it is built, and its action calls the shell's flow.
class ShellCommands {
  /// Constructor taking what the commands read, and the flows their actions call.
  ShellCommands({
    required this.ports,
    required this.machines,
    required this.settings,
    required this.shell,
    required this.operations,
    required this.notifications,
    required this.hostRuns,
    required this.runs,
    required this.signInsAfterAFailedStart,
    required this.organization,
    required this.centralReleases,
  });

  /// The flows a command's action calls.
  final ShellCommandPorts ports;

  /// The machines watched.
  final Machines machines;

  /// The person's settings.
  final Settings settings;

  /// Where the window is.
  final ShellModel shell;

  /// The operations running.
  final Operations operations;

  /// The notifications raised.
  final Notifications notifications;

  /// The host preparations run from this window.
  final HostRuns hostRuns;

  /// The unattended runs, by operation.
  final Map<String, UnattendedRun> runs;

  /// The sign-ins offered on a start that failed, by operation.
  final Map<String, SigningIn> signInsAfterAFailedStart;

  /// The organization this computer reads, or null where it reads none.
  final Organization? organization;

  /// The host `main`s brought to central from a project's page.
  final CentralReleases centralReleases;

  /// What is on the machine being acted on while it is watched; null while it is listed and not watched yet.
  FleetModel? get _fleet => machines.watching(machines.current);

  /// The commands; those of blocks, of which there may be thousands, only where [ofBlocks] asks.
  List<Command> all({bool ofBlocks = false}) {
    final machine = ports.machinePlaceOwner();
    final scoped = <String, Command>{
      if (machine != null)
        for (final command in _ofTheMachine(machine)) command.id: command,
    };
    final all = [..._unscopedCommands(), if (ofBlocks) ...ports.blockCommands()];
    final ids = all.map((command) => command.id).toSet();
    return [
      for (final command in all)
        // What the open page's machine does not offer is not there, rather than the current machine's in its place.
        if ((machine == null || scoped.containsKey(command.id) || !_missingOn(machine, command)) &&
            !_needsAPoreloHere(machine ?? machines.current, command))
          scoped[command.id] ?? _commandForItem(command).unless(itemScopeProblem(command)),
      for (final command in scoped.values)
        if (!ids.contains(command.id) && (machine == null || !_needsAPoreloHere(machine, command))) command,
    ];
  }

  /// What can be done with [machine] itself, on its page.
  List<Command> _ofTheMachine(Machine machine) => [
    ...machineMenu(on: machine),
    ...[machinePanic(machine), machineLetRunOn(machine)].servedBy(machines.watching(machine)),
  ];

  /// Whether [command] asks the Porelo of [machine], which is this computer and has none.
  bool _needsAPoreloHere(Machine machine, Command command) =>
      machines.lacksPorelo(machine) &&
      (const {'vault', 'agents', 'fleet'}.contains(command.id.split('.').first) ||
          const {
            'machine.start',
            'machine.stop',
            'machine.doctor',
            'machine.panic',
            'machine.letRunOn',
            'machine.clear',
            'machine.addUser',
            'machine.addDrive',
            'machine.takeDown',
            'machine.providers',
            'machine.connections',
            'machine.destinations',
            'project.default',
          }.contains(command.id));

  /// Whether [command] is one of a machine itself that [machine] offers no function for.
  bool _missingOn(Machine machine, Command command) =>
      const {'machine', 'vault', 'agents'}.contains(command.id.split('.').first) &&
      !servesCommand(machines.watching(machine), command.id);

  Command _commandForItem(Command command) {
    if (command.id != 'project.default' ||
        shell.section != Section.project ||
        shell.itemProject != defaultProject ||
        shell.itemMachine != machines.current) {
      return command;
    }
    final project = projectsOnMachine(
      machines,
      machines.current,
    ).where((project) => project.name == defaultProject).firstOrNull;
    if (project == null) return command;
    return pageProjectCommands(
          machines.current,
          project,
        ).where((command) => command.id == 'project.default').firstOrNull ??
        command;
  }

  /// Why [command] cannot be run from the open page of an item, or null: the words say what to open again.
  String? itemScopeProblem(Command command) {
    final scoped =
        {
          Home.machineTitle,
          Home.machineMenu,
          Home.machineVault,
          Home.projectMenu,
          Home.repositoryRow,
          Home.startTile,
        }.contains(command.home) ||
        command.id == 'project.default' ||
        command.id == 'detail.open' ||
        command.id.startsWith('work.') ||
        command.id.startsWith('vault.') ||
        command.id.startsWith('machine.') ||
        command.id.startsWith('fleet.') ||
        command.id.startsWith('agents.');
    if (scoped &&
        {Section.machine, Section.project}.contains(shell.section) &&
        shell.itemMachine != null &&
        (ports.pageMachine(shell.itemMachine!) != machines.current ||
            hostRuns.preparing.any((run) => run.name == shell.itemMachine!.name))) {
      return 'Open this machine again before running its commands.';
    }
    if (scoped &&
        shell.section == Section.project &&
        shell.itemProject != null &&
        shell.itemProject != _fleet?.selectedProject?.name &&
        !(shell.itemProject == defaultProject && _fleet?.selectedProject == null)) {
      return 'Open this project again before running its commands.';
    }
    return null;
  }

  List<Command> _unscopedCommands() => commandsFor(
    selectedProjectWaits: switch (_fleet?.selectedProject?.name) {
      final name? => ports.waitWhyNot(machines.current, name),
      null => null,
    },
    viewActions: [
      ..._viewActions(),
      ...ports.organizationFactsCommands(),
      ?ports.putProjectHere(ports.machinePlaceOwner() ?? machines.current),
      myKeyCommand(open: () => ports.chooseTreePlace(const ShellPlace(Section.cards), false)),
      for (final (name, path) in ports.blockLogFiles())
        Command(
          id: 'log.block $name $path',
          label: 'Open the log of $name: $path',
          group: logsGroup,
          home: Home.appBar,
          run: () => unawaited(ports.openTheLog('the log of $name', path)),
        ),
      ...logCommands(
        windowsLog: windowLogFile(desk),
        open: (what, path) => unawaited(ports.openTheLog(what, path)),
        level: settings.logLevel.value,
        choose: (level) {
          unawaited(settings.setLogLevel(level));
          unawaited(ports.tellTheBlocksLevel(level));
        },
      ),
      for (final line in ports.blockLevelRefusals())
        Command(
          id: 'log.level.kept $line',
          label: 'Log level: $line',
          group: logsGroup,
          home: Home.appBar,
          unavailable: line,
          run: () {},
        ),
      ...tracesCommands(choice: settings.traces.value, choose: (choice) => unawaited(settings.setTraces(choice))),
    ],
    fleet: _fleet,
    machine: machines.current,
    hostRuns: hostRuns,
    hostActions: [...hostCommands(machines.current), for (final run in hostRuns.preparing) ...preparationCommands(run)],
    canForget: machines.all.length > 1 && !machines.current.isAlwaysListed,
    shell: shell,
    settings: settings,
    operations: operations,
    notifications: notifications,
    openFinder: ports.openFinder,
    checkWorkCanStart: ports.checkWorkCanStart,
    askToRemove: ports.askToRemove,
    askWhichLog: ports.askWhichLog,
    openSession: ports.openSession,
    openDetail: ports.openWork,
    startTheRunAgain: ports.startTheRunAgain,
    recreate: ports.recreate,
    nameTheWork: ports.nameTheWork,
    widenTheWork: (_) => ports.widenTheWork(),
    enforceOnTheWork: (_) => ports.enforceOnTheWork(),
    narrowTheWork: (_) => ports.narrowTheWork(),
    openView: ports.openView,
    holdsView: ports.holdsView,
    talkForTheWork: ports.talkForTheWork,
    roomOfTheWork: ports.roomOfTheWork,
    tellTheWork: (task) => unawaited(ports.tellTheWork(task)),
    handInTo: (task) => unawaited(ports.handInTo(task)),
    takeBackFrom: (task) => unawaited(ports.takeBackFrom(task)),
    takeOutOf: (task) => unawaited(ports.takeOutOf(task)),
    whyNotTakeOut: ports.whyNotTakeOut,
    refreshFromItsSource: (task) => unawaited(ports.refreshFromItsSource(task)),
    certifyAgain: (task) => unawaited(ports.certifyAgain(task)),
    unlockTheVault: _canUnlockHere ? () => unawaited(ports.unlockMachine(machines.current)) : null,
    openTheGate: ports.openTheGate,
    openEgress: ports.openEgress,
    removeWhatWasBuilt: ports.removeWhatWasBuilt,
    whyNoRemoval: ports.whyNoRemoval(machines.current, _fleet?.selectedProject?.name ?? ''),
    clearTheProject: ports.clearTheProject,
    startTheAgents: switch (_fleet?.selectedProject?.project.name) {
      final name? => () => unawaited(ports.startTheAgents(name)),
      null => null,
    },
    checkTheMachine: ports.checkTheMachine,
    startThenCheck: () => unawaited(ports.startThenCheck()),
    showTheProviders: ports.showTheProviders,
    prepareTheProject: ports.prepareTheProject,
    showTheForges: ports.showTheForges,
    showTheBackups: ports.showTheBackups,
    syncTheUpstream: ports.syncTheUpstream,
    startWork: ports.startWork,
    openItsForge: () => unawaited(ports.openItsForge()),
    itsForgeIsMissing: ports.itsForgeIsMissing(),
    showTheDefault: () => unawaited(ports.showTheDefault()),
    showAgents: ports.showAgents,
    showTheVault: ports.showTheVault,
    showConnections: () => unawaited(ports.showConnections()),
    showDestinations: ports.showDestinations,
    stopEverything: ports.stopEverything,
    stopEverywhere: ports.stopEverywhere,
    letItRunOn: () => unawaited(ports.letItRunOn()),
    watchAnotherMachine: ports.addAMachine,
    prepareServer: ports.openPrepare,
    startTheDaemon: () => unawaited(ports.startTheDaemon()),
    stopTheDaemon: () => unawaited(ports.stopTheDaemon()),
    forget: ports.forget,
    clearTheMachine: ports.clearTheMachine,
    showAbout: ports.showAbout,
    refreshAll: () => unawaited(ports.refreshAll()),
    anyAnswering: machines.all.any((each) => machines.watching(each)?.reachability == Reachability.connected),
    vault: ports.vault(),
    actOnTheVault: (act) => unawaited(ports.actOnTheVault(act)),
    askKeepResolved: () => unawaited(ports.askKeepResolved()),
    askReadyRelays: () => unawaited(ports.askReadyRelays()),
    addAUser: () => unawaited(ports.addAUser(machines.current)),
    whyNoFurtherUser: whyNoFurtherUser(machines.current, settings, organization?.view),
    addADrive: () => unawaited(ports.addADrive(machines.current)),
    whyNoDrive: whyNoDrive(machines.current),
    unlockWithThePassphrase: _canUnlockHere ? () => unawaited(ports.unlockMachine(machines.current)) : null,
    makeTheVault: _canMakeHere ? () => unawaited(ports.makeTheVault()) : null,
  );

  /// Whether the current machine's own `porelo` can be reached for a terminal.
  bool get _canUnlockHere => unlockCommandFor(machines.current) != null;

  /// Whether the current machine's vault can be made here: never a server's this window set up, whose setup makes it.
  bool get _canMakeHere => makeCommandFor(machines.current) != null;

  /// What is on the machine called [name]; null while it is not watched.
  FleetModel? _named(String name) => switch (machines.all.where((each) => each.name == name).firstOrNull) {
    final machine? => machines.watching(machine),
    null => null,
  };

  UnattendedRun? get _openedRun => switch (shell.opened) {
    OperationOpened(:final id) => runs[id],
    _ => null,
  };

  List<Command> _viewActions() {
    final signIn = switch (shell.opened) {
      OperationOpened(:final id) => signInsAfterAFailedStart[id],
      _ => null,
    };
    final signingIn = <Command>[
      if (signIn != null)
        ...[
          signInCommand(signIn),
          importTheSignInCommand(signIn),
          signInAnywayCommand(signIn),
        ].servedBy(_named(signIn.machine)),
    ];
    final run = _openedRun;
    if (run != null) {
      return [
        leaveWorkCommand(shell.close, unavailable: run.operation.running ? 'the start is still running' : null),
        restartCommand(run),
        ...signingIn,
      ];
    }
    return signingIn;
  }

  /// The command that starts the task of [run] again, with why it cannot where it cannot.
  Command restartCommand(UnattendedRun run) => restartRunCommand(
    task: run.task,
    again: () => ports.startTheRunAgain(run.machine, run.task!),
    unavailable: run.operation.running
        ? 'the start is still running'
        : run.operation.failed
        ? 'the start failed'
        : !machines.all.contains(run.machine)
        ? 'the machine is no longer watched'
        : notAnswering(run.fleet) ?? StartWork.whyNot(run.configuration),
  );

  /// The menu belongs to its named machine, including its availability reasons and delayed actions.
  List<Command> machineMenu({Machine? on}) {
    final machine = on ?? machines.current;
    final fleet = machines.watching(machine);
    final vault = ports.toolsFor(machine).vault;
    final commands = machineCommands(
      fleet: fleet,
      machine: machine,
      hostRuns: hostRuns,
      hostActions: hostCommands(machine),
      canForget: machines.all.length > 1 && !machine.isAlwaysListed,
      reachedOverSsh: machine.needsATunnel,
      canStart: machine.canBeStartedHere,
      checkTheMachine: () => unawaited(ports.checkTheMachine(on: machine)),
      startThenCheck: () => unawaited(ports.startThenCheck(on: machine)),
      showTheProviders: () => unawaited(ports.showTheProviders(on: machine)),
      showTheVault: () => unawaited(ports.showTheVault(on: machine)),
      showConnections: () => unawaited(ports.showConnections(on: machine)),
      showDestinations: () => ports.showDestinations(on: machine),
      showAgents: () => unawaited(ports.showAgents(on: machine)),
      startTheDaemon: () => unawaited(ports.startTheDaemon(on: machine)),
      stopTheDaemon: () => unawaited(ports.stopTheDaemon(on: machine)),
      forget: () => unawaited(ports.forget(on: machine)),
      clearTheMachine: () => unawaited(ports.clearTheMachine(on: machine)),
      vault: vault,
      actOnTheVault: (act) => unawaited(ports.actOnTheVault(act, on: machine)),
      addAUser: () => unawaited(ports.addAUser(machine)),
      whyNoFurtherUser: whyNoFurtherUser(machine, settings, organization?.view),
      addADrive: () => unawaited(ports.addADrive(machine)),
      whyNoDrive: whyNoDrive(machine),
      unlockWithThePassphrase: unlockCommandFor(machine) != null ? () => unawaited(ports.unlockMachine(machine)) : null,
      makeTheVault: makeCommandFor(machine) != null ? () => unawaited(ports.makeTheVault(on: machine)) : null,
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
            run: () => unawaited(ports.refreshMachine(machine)),
            unavailable: command.unavailable,
          )
        else
          command,
      if (ports.changeVm case final change?) ...vmCommands(machines, machine, run: (start) => change(machine, start)),
    ];
  }

  /// The command that stops everything on [machine].
  Command machinePanic(Machine machine) => Command(
    id: 'machine.panic',
    label: 'Stop everything on this machine',
    group: 'Machine',
    home: Home.machineTitle,
    danger: true,
    shortcut: const SingleActivator(LogicalKeyboardKey.period, control: true, shift: true),
    unavailable: notAnswering(machines.watching(machine)),
    run: () => unawaited(ports.stopEverything(on: machine)),
  );

  /// The command that lifts the emergency stop's hold on [machine].
  Command machineLetRunOn(Machine machine) => letRunOnCommand(
    fleet: machines.watching(machine),
    run: () => unawaited(ports.letItRunOn(on: machine)),
  );

  /// The commands of [machine] as a host: its connection, its setup and its take-down.
  List<Command> hostCommands(Machine machine) {
    final run = hostRuns.of(machine.hostProject);
    return [
      if (machines.all.contains(machine) && !machine.isAlwaysListed)
        connectionCommand(
          machine: machine,
          run: () => unawaited(machine.disconnected ? machines.reconnect(machine) : machines.disconnect(machine)),
        ),
      if (machines.all.contains(machine) && machine.kind == 'host' && settings.hostUp(machine.hostProject) != null)
        runHostSetupAgainCommand(
          project: machine.hostProject,
          hostRuns: hostRuns,
          run: () => unawaited(ports.runSetupAgain(machine)),
        ),
      if (run != null)
        hostProtocolCommand(
          project: run.project,
          open: () => unawaited(ports.openHostRun(run)),
          home: Home.machineMenu,
        ),
      if (machine.kind == 'host')
        showRecoveryCodeCommand(
          host: hostNameOf(machine, settings),
          run: () => unawaited(ports.showRecoveryCode(hostNameOf(machine, settings))),
          unavailable: ports.whyNoRecoveryCode(hostNameOf(machine, settings)),
        ),
      ...hostMachineCommands(
        machine: machine,
        settings: settings,
        hostRuns: hostRuns,
        takeDown: () => unawaited(ports.takeDown(machine)),
        whyNotRoot: rootWayOf(machine, settings, organization?.view).why,
        giveUp: (host) => unawaited(ports.giveUpHost(host)),
        poreloHere: machines.poreloIsInstalledHere,
      ),
    ];
  }

  /// The commands of a host's setup run [run] that is under way or kept.
  List<Command> preparationCommands(HostPreparation run) => [
    run.needsYou && !run.ready
        ? hostPreparationCommand(
            project: run.project,
            open: () => unawaited(ports.openHostRun(run)),
            home: Home.machineRow,
          )
        : hostProtocolCommand(project: run.project, open: () => unawaited(ports.openHostRun(run))),
    ...hostRecoveryCommands(
      run: run,
      access: hostRuns.hostAccess,
      goOn: () => unawaited(hostRuns.resume(run)),
      takeDown: () => unawaited(ports.openTheTakeDownDialog(project: run.project)),
    ),
  ];

  /// A machine's row under *Organization*: with nothing kept here, the organization's card is what it goes by.
  Command takeOffCommand(OrganizationHost host) {
    final access = hostRuns.hostAccess!;
    final kept = settings.hostUp(host.name);
    return organizationCommand(
      id: 'takeOff/${host.name}',
      label: 'Take Porelo off this machine…',
      danger: true,
      unavailable: access.whyNotTakeDown(host.name) ?? (kept == null ? access.whatTakingOffLacks(host) : null),
      run: () => unawaited(
        ports.openTheTakeDownDialog(
          project: host.name,
          fromTheCard: kept == null ? access.takingOffRecord(host) : null,
        ),
      ),
    );
  }

  /// A project card's menu, judged for that project and run with it selected.
  List<Command> projectMenu(ProjectOnScreen project, {Machine? on}) => <Command>[
    for (final command in projectCommands(
      project: project,
      settings: settings,
      fleet: on == null ? _fleet : machines.watching(on),
      hostRuns: hostRuns,
      notifications: notifications,
      openTheGate: ports.openTheGate,
      openEgress: ports.openEgress,
      prepareTheProject: ports.prepareTheProject,
      syncTheUpstream: ports.syncTheUpstream,
      showTheBackups: ports.showTheBackups,
      checkWorkCanStart: ports.checkWorkCanStart,
      removeWhatWasBuilt: ports.removeWhatWasBuilt,
      whyNoRemoval: ports.whyNoRemoval(on ?? machines.current, project.name),
      clearTheProject: ports.clearTheProject,
      openItsForge: () => unawaited(ports.openItsForge()),
      itsForgeIsMissing: ports.itsForgeIsMissing(project),
      showTheDefault: () => unawaited(ports.showTheDefault()),
      startTheAgents: () => unawaited(ports.startTheAgents(project.name)),
      waits: ports.waitWhyNot(on ?? machines.current, project.name),
    ))
      // Run on the project's own machine, with it chosen there: a row on Projects can be another
      // machine's than the one acted on.
      command.after(() {
        if (on != null) machines.select(on);
        if (_fleet case final fleet?) {
          fleet.selectProject(project.name);
        } else {
          ports.notWatchedYet();
        }
      }),
  ];

  /// A tile's actions, judged on the tile's own machine and run with its work selected there.
  List<Command> tileActions(Tile tile) => <Command>[
    seeItsDetailsCommand(run: ports.openWork).after(() => ports.actOn(tile)),
    for (final command in workCommands(
      task: tile.task,
      fleet: tile.fleet,
      machine: tile.machine,
      askToRemove: ports.askToRemove,
      askWhichLog: ports.askWhichLog,
      openSession: ports.openSession,
      startTheRunAgain: ports.startTheRunAgain,
      recreate: ports.recreate,
      nameTheWork: ports.nameTheWork,
      widenTheWork: (_) => ports.widenTheWork(),
      enforceOnTheWork: (_) => ports.enforceOnTheWork(),
      narrowTheWork: (_) => ports.narrowTheWork(),
      openView: ports.openView,
      holdsView: ports.holdsView,
      talkForTheWork: ports.talkForTheWork,
      roomOfTheWork: ports.roomOfTheWork,
      tellTheWork: (task) => unawaited(ports.tellTheWork(task)),
      handInTo: (task) => unawaited(ports.handInTo(task)),
      takeBackFrom: (task) => unawaited(ports.takeBackFrom(task)),
      takeOutOf: (task) => unawaited(ports.takeOutOf(task)),
      whyNotTakeOut: ports.whyNotTakeOut,
      refreshFromItsSource: (task) => unawaited(ports.refreshFromItsSource(task)),
      certifyAgain: (task) => unawaited(ports.certifyAgain(task)),
      unlockTheVault: ports.unlockFor(tile.machine),
    ))
      command.after(() => ports.actOn(tile)),
  ];

  /// The commands of [project]'s page on [machine].
  List<Command> pageProjectCommands(Machine machine, ProjectOnScreen project) {
    final watched = machines.all.contains(machine);
    final answering = watched && machines.watching(machine)?.reachability == Reachability.connected;
    final waits = ports.waitWhyNot(machine, project.name);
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
                (project.canStartWork || project.project.carried
                    ? StartWork.whyNot(project.project)
                    : 'This project is not on this machine.'),
      run: () {
        ports.openPageProject(machine, project.name);
        unawaited(project.name == defaultProject ? ports.startInDefault() : ports.startWork());
      },
    );
    return [
      openWork,
      ?ports.giveTokenFor(machine, project.name),
      projectWorkCommand(open: () => ports.showTheWorkOf(project.name)),
      if (watched)
        ...projectMenu(
          project,
          on: machine,
        ).where((command) => project.name != defaultProject || command.id != 'project.clear'),
      if (watched) ...centralCommands(machine, project, answering: answering),
    ];
  }

  /// *Bring it to central…* for [project] on [machine], and, once the machine said it holds no central token, the way
  /// to store it there; [answering] is whether the machine answers now. Hidden where it is no host of the project.
  ///
  /// [heard] is what the host said of how far it has come, where the page read it; the host's last word otherwise.
  List<Command> centralCommands(
    Machine machine,
    ProjectOnScreen project, {
    required bool answering,
    HostProgress? heard,
  }) {
    final progress = (heard ?? ports.heardFrom(machine))?.of(project.name);
    final listed = project.project.repositoryStates;
    final carriedAlone = ports.onTheOrganizationsPage(machine)
        ? organization?.view?.hosts
              .where((each) => each.name == machine.hostCard!.name)
              .firstOrNull
              ?.repositories[project.name]
        : null;
    final ahead = aheadOfCentral(
      listed: listed,
      progress: progress,
      carriedAlone: carriedAlone,
      atCentral: centralReleases.atCentral(machine.name, project.name),
    );
    final refusal = centralReleases.said(machine.name, project.name)?.refusal;
    final store = refusal?.kind == 'MissingCentralToken' && refusal!.storeCommand.isNotEmpty
        ? onTheMachine(machine, refusal.storeCommand, terminal: true)
        : null;
    return [
      bringToCentralCommand(
        ahead: ahead,
        hidden: project.name == defaultProject || !saysOfCentral(listed: listed, progress: progress),
        running: centralReleases.running(machine.name, project.name),
        unavailable: answering ? null : 'This machine is not connected.',
        run: () => unawaited(ports.bringToCentral(machine, project.name, ahead)),
      ),
      if (store != null)
        storeCentralTokenCommand(
          credential: refusal!.credential,
          unavailable: answering ? null : 'This machine is not connected.',
          run: () => ports.storeCentralToken(
            machine: machine,
            title: 'Store ${refusal.credential.isEmpty ? 'the central token' : refusal.credential} on ${machine.name}',
            explanation:
                'Type or paste your token for the central forge into the terminal. It goes straight to the '
                'machine and never through this program, and nothing here keeps it. Then bring it to central again.',
            command: store,
          ),
        ),
    ].servedBy(machines.all.contains(machine) ? machines.watching(machine) : null);
  }
}
