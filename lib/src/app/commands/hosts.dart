import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../host_access.dart';
import '../host_runs.dart';
import '../machines.dart';
import '../settings.dart';
import 'command.dart';

/// Taking Porelo off a host, and giving the host up, which this computer's own Porelo does and so stands only where
/// [poreloHere] says that it has one.
List<Command> hostMachineCommands({
  required Machine machine,
  required Settings settings,
  HostRuns? hostRuns,
  required VoidCallback takeDown,
  ValueChanged<String>? giveUp,
  String? Function(String host)? whyNotGiveUp,
  bool poreloHere = true,
}) => [
  if (machine.kind == 'host') ...[
    Command(
      id: 'machine.takeDown',
      label: 'Take Porelo off this machine…',
      group: 'Machine',
      home: Home.machineTitle,
      danger: true,
      run: takeDown,
      unavailable:
          _setupAgainUnavailable(hostRuns, machine.hostProject) ??
          hostRuns?.hostAccess?.whyNotTakeDown(settings.hostUp(machine.hostProject)?.hostName ?? machine.hostProject) ??
          (settings.hostUp(machine.hostProject) == null ? 'nothing was kept from putting it on a server' : null),
    ),
    if (poreloHere)
      giveUpHostCommand(
        host: hostNameOf(machine, settings),
        run: giveUp,
        unavailable: whyNotGiveUp ?? hostRuns?.whyNotGiveUp,
      ),
  ],
];

/// The name [machine]'s host goes by on its card.
String hostNameOf(Machine machine, Settings settings) => switch (settings.hostUp(machine.hostProject)?.hostName) {
  final name? when name.isNotEmpty => name,
  _ => machine.hostCard?.name ?? machine.name,
};

/// Shows the code a lost [host] is set up again with, as the same server.
Command showRecoveryCodeCommand({required String host, required VoidCallback run, String? unavailable}) => Command(
  id: 'host.code',
  label: 'Show the recovery code…',
  detail: 'With it a lost server is set up as the same one',
  group: 'Machine',
  home: Home.machineMenu,
  run: run,
  unavailable: unavailable,
);

/// Gives [host] up for good: its keys removed from the central forge, its identity deleted from this computer's vault.
Command giveUpHostCommand({
  required String host,
  ValueChanged<String>? run,
  String? Function(String host)? unavailable,
}) => Command(
  id: 'host.giveUp',
  label: 'Give this host up for good…',
  group: 'Machine',
  home: Home.machineTitle,
  danger: true,
  run: () => run?.call(host),
  unavailable: run == null ? 'not from here' : (unavailable ?? (_) => 'not from here')(host),
);

/// Stops watching a machine, with the same guard wherever removal is offered.
Command forgetMachineCommand({
  required bool canForget,
  required VoidCallback forget,
  Machine? machine,
  HostRuns? hostRuns,
  String label = 'Forget this machine',
}) => Command(
  id: 'machine.forget',
  label: label,
  group: 'Machine',
  home: Home.machineTitle,
  danger: true,
  run: forget,
  unavailable:
      (machine != null && machine.kind == 'host' ? _setupAgainUnavailable(hostRuns, machine.hostProject) : null) ??
      (canForget ? null : 'it is the only machine watched'),
);

/// Opens the dialog for completing a host setup stop.
Command hostPreparationCommand({
  required String project,
  required VoidCallback open,
  bool resolved = false,
  Home home = Home.attentionRow,
}) => Command(
  id: 'host.preparation',
  label: 'Complete setup on the machine',
  group: '$project server',
  home: home,
  run: open,
  unavailable: resolved ? 'this row is resolved' : null,
);

/// Opens a preparing server's complete protocol and stop controls.
Command hostProtocolCommand({required String project, required VoidCallback open, Home home = Home.machineRow}) =>
    Command(
      id: 'host.protocol',
      label: 'Open the machine protocol',
      detail: 'What its setup did, step by step',
      group: '$project server',
      home: home,
      run: open,
    );

/// Opens a terminal on [machine] as the person's own account, over ssh, from its *SSH Console*.
Command openSshConsoleCommand({required String machine, required VoidCallback open, String? unavailable}) => Command(
  id: 'machine.sshConsole',
  label: 'Open the SSH console',
  group: machine,
  home: Home.none,
  run: open,
  unavailable: unavailable,
);

/// Opens a terminal on [machine] as root, over ssh, from its *SSH Console*, for a person listed as its admin.
Command openRootSshConsoleCommand({required String machine, required VoidCallback open, String? unavailable}) =>
    Command(
      id: 'machine.sshConsoleRoot',
      label: 'Open the SSH console as root',
      group: machine,
      home: Home.none,
      run: open,
      unavailable: unavailable,
    );

/// Copies the public protocol without reopening setup inputs or a terminal.
Command copyHostProtocolCommand({required String project, required VoidCallback copy}) => Command(
  id: 'host.copyProtocol',
  label: 'Copy the protocol',
  group: '$project server',
  home: Home.openedView,
  run: copy,
);

/// Continues an interrupted setup from the row that names its server.
Command continueHostPreparationCommand({required String project, required VoidCallback goOn, bool resolved = false}) =>
    Command(
      id: 'host.goOn',
      label: 'Go on',
      group: '$project server',
      home: Home.attentionRow,
      run: goOn,
      unavailable: resolved ? 'this row is resolved' : null,
    );

String? _setupAgainUnavailable(HostRuns? hostRuns, String project) {
  final run = hostRuns?.of(project);
  return run != null && run.ready && (run.running || run.needsYou || run.interrupted)
      ? 'its setup is running again; see its protocol'
      : null;
}

/// Runs the saved setup of a ready server after its previous attempt ended; [run] asks first.
Command runHostSetupAgainCommand({required String project, required HostRuns hostRuns, required VoidCallback run}) =>
    Command(
      id: 'host.again',
      label: 'Run its setup again…',
      detail: 'Asks first; brings the host to its setup as it is now',
      group: '$project server',
      home: Home.machineMenu,
      run: run,
      unavailable: _setupAgainUnavailable(hostRuns, project) ?? hostRuns.againUnavailable(project),
    );

/// Continues the setup of a server, or takes Porelo off it, only after its previous command ended.
List<Command> hostRecoveryCommands({
  required HostPreparation run,
  required VoidCallback goOn,
  required VoidCallback takeDown,
  HostAccess? access,
}) {
  final resume = resumeHostPreparationCommand(run: run, resume: goOn, home: Home.machineRow);
  return [
    resume,
    Command(
      id: 'host.takeDown',
      label: 'Take Porelo off this machine…',
      group: run.name,
      home: Home.machineRow,
      run: takeDown,
      unavailable: resume.unavailable ?? access?.whyNotTakeDown(run.record.hostName),
    ),
  ];
}

/// Continues an interrupted setup or retries a failed attempt after the previous command ended.
Command resumeHostPreparationCommand({
  required HostPreparation run,
  required VoidCallback resume,
  Home home = Home.openedView,
}) => Command(
  id: run.interrupted ? 'host.goOn' : 'host.retry',
  label: run.interrupted ? 'Go on' : 'Try again',
  group: run.name,
  home: home,
  run: resume,
  unavailable:
      run.lockProblem ??
      (run.running
          ? 'the machine setup command is still running'
          : run.ready && !run.needsYou && !run.interrupted || run.takenOff
          ? 'preparation has ended'
          : null),
);
