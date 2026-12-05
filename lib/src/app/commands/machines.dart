import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../desk.dart';
import '../fleet_model.dart';
import '../host_runs.dart';
import '../machines.dart';
import '../vault.dart';
import '../window_log.dart' show LogLevel;
import 'command.dart';
import 'hosts.dart';
import 'work.dart';

/// The group of the links to the logs, a section of their own under Options.
const logsGroup = 'Logs';

/// The link that opens the window's log at [windowsLog], naming its file. [open] opens it and tells the person what
/// came of it.
///
/// Beside it, how much the logs hold: [level] is the person's choice, [choose] makes another.
List<Command> logCommands({
  required String windowsLog,
  required void Function(String what, String? path) open,
  LogLevel level = LogLevel.info,
  void Function(LogLevel level)? choose,
}) => [
  Command(
    id: 'log.window',
    label: 'Open the window’s log: $windowsLog',
    group: logsGroup,
    home: Home.appBar,
    run: () => open('the window’s log', windowsLog),
  ),
  if (choose != null) ...[
    for (final each in LogLevel.values.reversed)
      Command(
        id: 'log.level.${each.word.toLowerCase()}',
        label: 'Log level: ${each.word}${each == LogLevel.info ? ' (the usual)' : ''}',
        group: logsGroup,
        home: Home.appBar,
        checked: each == level,
        run: () => choose(each),
      ),
  ],
];

/// Opens Element without sending any part of the once-shown login to its website.
Command openElementCommand() => Command(
  id: 'open-element',
  label: 'Open Element',
  group: 'Messages',
  home: Home.messagesDialog,
  run: () => unawaited(desk.open('https://app.element.io/')),
);

/// Ends this computer's connection to a machine that stays listed, or brings it back.
Command connectionCommand({required Machine machine, required VoidCallback run}) => Command(
  id: machine.disconnected ? 'machine.connect' : 'machine.disconnect',
  label: machine.disconnected ? 'Connect' : 'Disconnect',
  group: 'Machine',
  home: Home.machineMenu,
  run: run,
);

/// Whether [command] connects to a machine or disconnects from it, which any watched machine offers.
bool _isConnection(Command command) => command.id == 'machine.connect' || command.id == 'machine.disconnect';

/// The machine's daemon actions and any host lifecycle actions, sharing one home.
List<Command> machineCommands({
  required FleetModel? fleet,
  Machine? machine,
  HostRuns? hostRuns,
  required bool canForget,
  required bool reachedOverSsh,
  bool canStart = false,
  required VoidCallback checkTheMachine,
  VoidCallback? startThenCheck,
  required VoidCallback showTheProviders,
  required VoidCallback showTheVault,
  VoidCallback? showConnections,
  VoidCallback? showDestinations,
  required VoidCallback showAgents,
  required VoidCallback startTheDaemon,
  required VoidCallback stopTheDaemon,
  required VoidCallback forget,
  List<Command> hostActions = const [],
  VoidCallback? clearTheMachine,
  required Vault vault,
  required void Function(VaultAct act) actOnTheVault,
  required VoidCallback addAUser,
  VoidCallback? unlockWithThePassphrase,
  VoidCallback? makeTheVault,
}) {
  final notConnected = notAnswering(fleet);
  final connected = notConnected == null;
  return <Command>[
    // The one thing a machine that is not answering can still be asked, and only while this
    // interface is the one that logs in: everything else here needs the daemon that is missing.
    Command(
      id: 'machine.start',
      label: 'Start Porelo on this machine',
      group: 'Machine',
      home: Home.machineMenu,
      run: startTheDaemon,
      unavailable: !reachedOverSsh && !canStart
          ? 'its socket is forwarded by somebody else'
          : connected
          ? 'it is already answering'
          : null,
    ),
    // The other half of starting: what a console can do, this can. Tasks run on without their
    // daemon, so what it costs is said before it is done, and it is done only for a machine this
    // interface logs into.
    Command(
      id: 'machine.stop',
      label: 'Stop Porelo on this machine',
      group: 'Machine',
      home: Home.machineMenu,
      run: stopTheDaemon,
      unavailable: !reachedOverSsh ? 'its socket is forwarded by somebody else' : notConnected,
    ),
    Command(
      id: 'machine.doctor',
      label: 'Check whether this machine can run anything',
      group: 'Machine',
      home: Home.machineMenu,
      // Asked of the daemon, so a machine with none running is offered to start it first, where
      // this interface can: precisely then is the check most wanted.
      run: connected || startThenCheck == null || !(reachedOverSsh || canStart) ? checkTheMachine : startThenCheck,
      unavailable: connected || (startThenCheck != null && (reachedOverSsh || canStart))
          ? null
          : 'Porelo is not answering there, and it is not started from here',
    ),
    Command(
      id: 'fleet.refresh',
      label: 'Refresh from the backend',
      group: 'Machine',
      home: Home.machineMenu,
      shortcut: const SingleActivator(LogicalKeyboardKey.f5),
      run: () => unawaited(fleet?.refresh()),
      unavailable: fleet == null
          ? notWatchedYet
          : fleet.noProject
          ? noProjectThere
          : null,
    ),
    Command(
      id: 'fleet.reconnect',
      label: 'Reconnect to the backend',
      group: 'Machine',
      home: Home.machineMenu,
      run: () => unawaited(fleet?.connect()),
      unavailable: fleet == null
          ? notWatchedYet
          : fleet.noProject
          ? noProjectThere
          : null,
    ),
    // Watching it or not is as everyday as refreshing it.
    ...hostActions.where(_isConnection),
    Command(
      id: 'vault.show',
      label: 'Show the vault',
      group: 'Machine',
      home: Home.machineMenu,
      submenu: 'Vault',
      run: showTheVault,
      unavailable: notConnected,
    ),
    // A fresh machine has no store, and every later step starts from one being there.
    Command(
      id: 'vault.make',
      label: 'Make the vault, in a terminal',
      group: 'Machine',
      home: Home.machineMenu,
      submenu: 'Vault',
      run: makeTheVault ?? () {},
      unavailable:
          notConnected ??
          (!vault.missing
              ? 'this machine has one already'
              : makeTheVault == null
              ? 'its socket is forwarded by somebody else, so nothing here reaches its porelo'
              : null),
    ),
    // The first opening is always by the passphrase: a device can only be enrolled into an open
    // vault. Typed into the machine's own `porelo`, never into this program.
    Command(
      id: 'vault.passphrase',
      label: 'Open the vault with its passphrase, in a terminal',
      group: 'Machine',
      home: Home.machineMenu,
      submenu: 'Vault',
      run: unlockWithThePassphrase ?? () {},
      unavailable:
          notConnected ??
          (vault.readable
              ? 'it is already open'
              : unlockWithThePassphrase == null
              ? 'its socket is forwarded by somebody else, so nothing here reaches its porelo'
              : null),
    ),
    // The same three the button beside the stop offers one at a time, so each is reachable whichever
    // one the button shows: an open store on a device that is not enrolled still has to be shut.
    for (final (act, id, label) in <(VaultAct, String, String)>[
      (VaultAct.enroll, 'vault.enroll', 'Enroll this device on this machine'),
      (VaultAct.open, 'vault.open', 'Open the vault with this device'),
      (VaultAct.shut, 'vault.shut', 'Shut the vault'),
    ])
      Command(
        id: id,
        label: label,
        group: 'Machine',
        home: Home.machineMenu,
        submenu: 'Vault',
        run: () => actOnTheVault(act),
        unavailable: notConnected ?? vault.whyNot(act),
      ),
    Command(
      id: 'machine.providers',
      label: 'Show what this machine can authenticate against',
      group: 'Machine',
      home: Home.machineMenu,
      submenu: 'What it connects to',
      run: showTheProviders,
      unavailable: notConnected,
    ),
    // What it connects out with is listed with the vault shut too: the list holds no secret.
    Command(
      id: 'machine.connections',
      label: 'Connections — how this machine connects out',
      group: 'Machine',
      home: Home.machineMenu,
      submenu: 'What it connects to',
      run: showConnections ?? () {},
      unavailable: notConnected,
    ),
    // Declared as files at the machine, and managed here as well: what a console can, this can.
    Command(
      id: 'machine.destinations',
      label: 'Destinations — the services a credential can be for',
      group: 'Machine',
      home: Home.machineMenu,
      submenu: 'What it connects to',
      run: showDestinations ?? () {},
      unavailable: showDestinations == null ? 'not offered here' : notConnected,
    ),
    // Needs no daemon: root logs in and Porelo's setup script makes the user, as for a new machine.
    Command(
      id: 'machine.addUser',
      label: 'Add another user that runs work…',
      group: 'Machine',
      home: Home.machineMenu,
      submenu: 'Users and agents',
      run: addAUser,
    ),
    Command(
      id: 'agents.show',
      label: 'Show the agents installed here',
      group: 'Machine',
      home: Home.machineMenu,
      submenu: 'Users and agents',
      run: showAgents,
      unavailable: notConnected,
    ),
    // What a prepared host offers beyond any machine: its setup, its protocol, taking it down.
    for (final command in hostActions)
      if (!_isConnection(command)) command.inSubmenu('Server'),
    Command(
      id: 'machine.clear',
      label: 'Clear this machine of everything Porelo put there…',
      group: 'Machine',
      home: Home.machineMenu,
      danger: true,
      run: clearTheMachine ?? () {},
      unavailable: clearTheMachine == null ? 'not from here' : null,
    ),
    forgetMachineCommand(canForget: canForget, forget: forget, machine: machine, hostRuns: hostRuns),
  ];
}

/// Opens the selected project's existing work under Work.
Command projectWorkCommand({required VoidCallback open}) =>
    Command(id: 'project.itsWork', label: 'Its work, under Work', group: 'Project', home: Home.startTile, run: open);

/// Opens the person's own key and card, from the title bar's options.
Command myKeyCommand({required VoidCallback open}) =>
    Command(id: 'identity.open', label: 'My key and card…', group: 'Options', home: Home.appBar, run: open);

/// Opens an item's details without running the item's main action.
Command listOpenCommand({required String label, required Home home, required VoidCallback open}) =>
    Command(id: 'list.open', label: label, group: 'Details', home: home, run: open);

/// Discloses local details without navigating or changing the item.
Command listDisclosureCommand({required bool expanded, required VoidCallback toggle}) =>
    Command(id: 'list.disclose', label: expanded ? 'Show less' : 'Show more', group: 'Details', run: toggle);
