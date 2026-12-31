import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';

import 'commands/command.dart';
import 'commands/machines.dart';
import 'commands/projects.dart';
import 'commands/work.dart';
import 'desk.dart';
import 'fleet_backend.dart';
import 'fleet_model.dart';
import 'host_runs.dart';
import 'machine_functions.dart';
import 'machines.dart';
import 'notifications.dart';
import 'operations.dart';
import 'product.dart';
import 'settings.dart';
import 'shell_model.dart';
import 'start_work.dart';
import 'vault.dart';

export 'commands/attention.dart';
export 'commands/command.dart';
export 'commands/forge.dart';
export 'commands/hosts.dart';
export 'commands/machines.dart';
export 'commands/messages.dart';
export 'commands/projects.dart';
export 'commands/sign_in.dart';
export 'commands/work.dart';

/// Every action in the product, in the order the finder should offer them.
///
/// The finder, the title bar and the keyboard all read it, and each entry says where it lives.
///
/// This is the whole list, and it is deliberately shorter than the product will be: about a
/// third of the requirements have no backend method behind them, so their actions do not exist
/// to be named yet. See `doc/Contract-Gaps.md`. [selectedProjectWaits] is why the selected project's machine takes none of
/// its repositories now, as while it waits for its token.
List<Command> commandsFor({
  String? selectedProjectWaits,
  List<Command> viewActions = const [],
  required FleetModel? fleet,
  required Machine machine,
  HostRuns? hostRuns,
  List<Command> hostActions = const [],
  required bool canForget,
  required ShellModel shell,
  required Settings settings,
  required Operations operations,
  required Notifications notifications,
  required VoidCallback openFinder,
  required VoidCallback checkWorkCanStart,
  required void Function(Task task) askToRemove,
  required void Function(Task task) askWhichLog,
  required void Function(Task task) openSession,
  required VoidCallback openDetail,
  required void Function(Machine machine, Task task) startTheRunAgain,
  required void Function(Task task) recreate,
  required void Function(Task task) nameTheWork,
  required void Function(Task task) widenTheWork,
  required void Function(Task task) enforceOnTheWork,
  required void Function(Task task) narrowTheWork,
  void Function(Machine machine, Task task)? openView,
  bool Function(Machine machine, Task task)? holdsView,
  void Function(Task task)? talkForTheWork,
  void Function(Task task)? roomOfTheWork,
  void Function(Task task)? tellTheWork,
  void Function(Task task)? handInTo,
  void Function(Task task)? takeBackFrom,
  void Function(Task task)? takeOutOf,
  String? Function(Task? task, FleetBackend? on)? whyNotTakeOut,
  void Function(Task task)? refreshFromItsSource,
  void Function(Task task)? certifyAgain,
  VoidCallback? unlockTheVault,
  required VoidCallback openTheGate,
  required VoidCallback openEgress,
  required VoidCallback removeWhatWasBuilt,
  required String? whyNoRemoval,
  VoidCallback? clearTheProject,
  VoidCallback? startTheAgents,
  required VoidCallback checkTheMachine,
  VoidCallback? startThenCheck,
  required VoidCallback showTheProviders,
  required VoidCallback prepareTheProject,
  VoidCallback? showTheForges,
  required VoidCallback showTheBackups,
  required VoidCallback syncTheUpstream,
  required VoidCallback startWork,
  VoidCallback? openItsForge,
  String? itsForgeIsMissing,
  VoidCallback? showTheDefault,
  required VoidCallback showAgents,
  required VoidCallback showTheVault,
  VoidCallback? showConnections,
  VoidCallback? showDestinations,
  required VoidCallback stopEverything,
  required VoidCallback stopEverywhere,
  VoidCallback? letItRunOn,
  required VoidCallback watchAnotherMachine,
  FutureOr<void> Function()? prepareServer,
  required VoidCallback startTheDaemon,
  required VoidCallback stopTheDaemon,
  required VoidCallback forget,
  VoidCallback? clearTheMachine,
  required VoidCallback showAbout,
  required VoidCallback refreshAll,
  required bool anyAnswering,
  required Vault vault,
  required void Function(VaultAct act) actOnTheVault,
  VoidCallback? askKeepResolved,
  VoidCallback? askReadyRelays,
  required VoidCallback addAUser,
  String? whyNoFurtherUser,
  VoidCallback? addADrive,
  String? whyNoDrive,
  VoidCallback? unlockWithThePassphrase,
  VoidCallback? makeTheVault,
}) {
  final selectedProject = fleet?.selectedProject;
  final selectedTask = fleet?.selectedTask;
  final latest = operations.latest;

  return <Command>[
    ...viewActions,
    // The title bar: machines, options, about. Everything else lives where it acts.
    Command(
      id: 'machines.add',
      label: 'Add a machine…',
      group: 'Machines',
      home: Home.appBar,
      run: watchAnotherMachine,
    ),
    prepareServerCommand(open: prepareServer, access: hostRuns?.hostAccess),
    Command(
      id: 'appearance.light',
      label: 'Appearance: light',
      group: 'Options',
      home: Home.appBar,
      checked: settings.appearance == Appearance.light,
      run: () => settings.setAppearance(Appearance.light),
    ),
    Command(
      id: 'appearance.dark',
      label: 'Appearance: dark',
      group: 'Options',
      home: Home.appBar,
      checked: settings.appearance == Appearance.dark,
      run: () => settings.setAppearance(Appearance.dark),
    ),
    Command(
      id: 'appearance.system',
      label: 'Appearance: follow the desktop',
      group: 'Options',
      home: Home.appBar,
      checked: settings.appearance == Appearance.system,
      run: () => settings.setAppearance(Appearance.system),
    ),
    for (final (seconds, words) in const <(int, String)>[
      (0, 'off'),
      (30, 'every 30 seconds'),
      (60, 'every minute'),
      (300, 'every 5 minutes'),
    ])
      Command(
        id: 'refresh.every/$seconds',
        label: 'Refresh automatically: $words',
        group: 'Options',
        home: Home.appBar,
        checked: settings.refreshSeconds == seconds,
        run: () => settings.setRefreshSeconds(seconds),
      ),
    Command(
      id: 'addresses.hide',
      label: 'Hide addresses',
      group: 'Options',
      home: Home.appBar,
      checked: settings.hideAddresses,
      run: () => settings.setHideAddresses(hide: !settings.hideAddresses),
    ),
    Command(
      id: 'attention.retention',
      label: 'Keep resolved rows for: ${settings.keepResolvedMinutes} minutes…',
      group: 'Options',
      home: Home.appBar,
      run: () => askKeepResolved?.call(),
      unavailable: askKeepResolved == null ? 'options are unavailable here' : null,
    ),
    // No other system holds any.
    if (desk.isWindows)
      Command(
        id: 'connections.ready',
        label: 'Connections held ready: ${settings.readyRelays}…',
        group: 'Options',
        home: Home.appBar,
        run: () => askReadyRelays?.call(),
        unavailable: askReadyRelays == null ? 'options are unavailable here' : null,
      ),
    Command(
      id: 'refresh.all',
      label: 'Refresh every machine now',
      group: 'Machines',
      shortcut: const SingleActivator(LogicalKeyboardKey.f5, shift: true),
      run: refreshAll,
    ),
    Command(id: 'about.show', label: 'About $productName', group: 'About', home: Home.appBar, run: showAbout),
    Command(
      id: 'everywhere.panic',
      label: 'Stop everything on every machine',
      group: 'Machines',
      shortcut: const SingleActivator(LogicalKeyboardKey.period, control: true, shift: true, alt: true),
      run: stopEverywhere,
      unavailable: anyAnswering ? null : 'no machine is answering',
    ),
    ...[
      Command(
        id: 'machine.panic',
        label: 'Stop everything on this machine',
        group: 'Machine',
        home: Home.machineTitle,
        danger: true,
        // Shift as well as Control: nothing adjacent can be hit by mistake.
        shortcut: const SingleActivator(LogicalKeyboardKey.period, control: true, shift: true),
        run: stopEverything,
        unavailable: notAnswering(fleet),
      ),
      letRunOnCommand(fleet: fleet, run: letItRunOn),
    ].servedBy(fleet),
    ...machineCommands(
      fleet: fleet,
      machine: machine,
      hostRuns: hostRuns,
      hostActions: hostActions,
      canForget: canForget,
      reachedOverSsh: machine.needsATunnel,
      canStart: machine.canBeStartedHere,
      checkTheMachine: checkTheMachine,
      startThenCheck: startThenCheck,
      showTheProviders: showTheProviders,
      showTheVault: showTheVault,
      showConnections: showConnections,
      showDestinations: showDestinations,
      showAgents: showAgents,
      startTheDaemon: startTheDaemon,
      stopTheDaemon: stopTheDaemon,
      forget: forget,
      clearTheMachine: clearTheMachine,
      vault: vault,
      actOnTheVault: actOnTheVault,
      addAUser: addAUser,
      whyNoFurtherUser: whyNoFurtherUser,
      addADrive: addADrive,
      whyNoDrive: whyNoDrive,
      unlockWithThePassphrase: unlockWithThePassphrase,
      makeTheVault: makeTheVault,
    ),
    // Needs no machine either: the page says of each whether it was read.
    Command(
      id: 'forges.show',
      label: 'Central forges: where your repositories are',
      group: 'Project',
      home: Home.none,
      run: showTheForges ?? () {},
      unavailable: showTheForges == null ? 'not offered here' : null,
    ),
    ...projectCommands(
      project: selectedProject,
      settings: settings,
      fleet: fleet,
      hostRuns: hostRuns,
      notifications: notifications,
      openTheGate: openTheGate,
      openEgress: openEgress,
      prepareTheProject: prepareTheProject,
      syncTheUpstream: syncTheUpstream,
      showTheBackups: showTheBackups,
      checkWorkCanStart: checkWorkCanStart,
      removeWhatWasBuilt: removeWhatWasBuilt,
      whyNoRemoval: whyNoRemoval,
      clearTheProject: clearTheProject,
      openItsForge: openItsForge,
      itsForgeIsMissing: itsForgeIsMissing,
      showTheDefault: showTheDefault,
      startTheAgents: startTheAgents,
      waits: selectedProjectWaits,
    ),
    Command(
      id: 'work.start',
      label: 'Start work in this project',
      group: 'Work',
      home: Home.startTile,
      shortcut: const SingleActivator(LogicalKeyboardKey.keyN, control: true),
      run: startWork,
      unavailable: selectedProjectWaits ?? StartWork.whyNot(selectedProject?.project) ?? notAnswering(fleet),
    ),
    Command(
      id: 'detail.open',
      label: 'Open the selected work',
      group: 'Work',
      shortcut: const SingleActivator(LogicalKeyboardKey.enter, control: true),
      run: openDetail,
      unavailable: selectedTask == null ? 'no work selected' : null,
    ),
    Command(
      id: 'detail.close',
      label: 'Close what is open over the frame',
      group: 'Work',
      shortcut: const SingleActivator(LogicalKeyboardKey.escape),
      run: shell.close,
      unavailable: shell.canClose ? null : 'nothing is open over the frame',
    ),
    ...workCommands(
      task: selectedTask,
      fleet: fleet,
      machine: machine,
      askToRemove: askToRemove,
      askWhichLog: askWhichLog,
      openSession: openSession,
      startTheRunAgain: startTheRunAgain,
      recreate: recreate,
      nameTheWork: nameTheWork,
      widenTheWork: widenTheWork,
      enforceOnTheWork: enforceOnTheWork,
      narrowTheWork: narrowTheWork,
      openView: openView,
      holdsView: holdsView,
      talkForTheWork: talkForTheWork,
      roomOfTheWork: roomOfTheWork,
      tellTheWork: tellTheWork,
      handInTo: handInTo,
      takeBackFrom: takeBackFrom,
      takeOutOf: takeOutOf,
      whyNotTakeOut: whyNotTakeOut,
      refreshFromItsSource: refreshFromItsSource,
      certifyAgain: certifyAgain,
      unlockTheVault: unlockTheVault,
    ),
    Command(
      id: 'operations.show',
      label: 'Show what this session has run',
      group: 'Machine',
      home: Home.statusLine,
      shortcut: const SingleActivator(LogicalKeyboardKey.keyO, control: true),
      run: shell.openOperations,
    ),
    Command(
      id: 'operations.latest',
      label: 'Watch the last operation',
      group: 'Machine',
      run: () => shell.openOperation(latest!.id),
      unavailable: latest == null ? 'nothing has been run from here yet' : null,
    ),
    Command(
      id: 'operations.file',
      label: 'Open the file of everything that was run',
      group: 'Machine',
      run: () => unawaited(operations.openTheFile()),
      unavailable: operations.file == null ? 'nothing here keeps a file of it' : null,
    ),
    Command(
      id: 'finder.open',
      label: 'Find a command',
      group: 'Options',
      shortcut: const SingleActivator(LogicalKeyboardKey.keyK, control: true),
      run: openFinder,
    ),
  ];
}

/// Lifts the emergency stop's hold of the machine [fleet] watches; [run] null where it is lifted on the machine's page.
///
/// One entry for the current machine and for the machine whose page is open, so both say the same of that machine.
Command letRunOnCommand({required FleetModel? fleet, VoidCallback? run}) => Command(
  id: 'machine.letRunOn',
  label: 'Lift the stop on this machine',
  group: 'Machine',
  home: Home.machineHold,
  run: run ?? () {},
  unavailable:
      notAnswering(fleet) ??
      (run == null
          ? 'it is lifted on the machine\'s page'
          : fleet?.startsHeld == null
          ? 'it is not known whether an emergency stop holds this machine'
          : fleet?.holds?.emergency == null
          ? 'no emergency stop holds this machine'
          : null),
);

/// Renders a shortcut the way a keyboard is labeled.
String describeShortcut(SingleActivator shortcut) {
  final parts = <String>[
    if (shortcut.control) 'Ctrl',
    if (shortcut.alt) 'Alt',
    if (shortcut.shift) 'Shift',
    shortcut.trigger.keyLabel,
  ];
  return parts.join('+');
}
