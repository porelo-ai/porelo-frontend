import 'package:flutter/material.dart';

import '../../app/daemon_life.dart';
import '../../app/machines.dart';
import '../../app/tunnel.dart';
import '../lima_machine.dart';
import '../machine_switcher.dart';
import '../shell_services.dart';
import '../tokens.dart';
import '../wsl_machine.dart';

/// Asks whether to start Porelo on [machine], naming the line that would run.
Future<bool?> askToStartTheDaemon(BuildContext context, Machine machine) {
  final where = DaemonLife.whereToStart(machine);
  return showDialog<bool>(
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
}

/// Asks whether to stop Porelo on [machine], saying what that costs with [running] tasks and [waiting] questions.
Future<bool?> askToStopTheDaemon(BuildContext context, Machine machine, {required int running, required int waiting}) =>
    showDialog<bool>(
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

/// Asks for another machine to watch, with what [services] give the wizard; [starting] starts the daemon of a machine
/// the dialog asks about, [only] limits the kinds offered and [thenConnections] is called where the wizard goes on to
/// the machine's connections. [kept] is a machine on the list already whose Lima VM Porelo is set up in.
Future<Machine?> askForAMachineWatchedBy(
  BuildContext context,
  ShellServices services, {
  required MachineKind? only,
  required Future<Started> Function(Machine) starting,
  required void Function() thenConnections,
  String server = '',
  Machine? kept,
}) => askForAMachine(
  only: only,
  kept: kept,
  wslLast: !services.machines.poreloIsInstalledHere,
  server: server,
  context,
  // As the side bar lists them: this machine is listed though nothing was saved for it.
  taken: listedMachines(services.machines).map((each) => each.name),
  trying: services.machines.tryMachine,
  starting: starting,
  hostKeys: services.machines.hostKeys,
  setup: services.machines.setup,
  workUser: services.settings.workUser,
  draft: services.settings.setupDraft,
  remember: services.settings.setSetupDraft,
  openTerminal: services.sessions.openTerminal,
  countKeyslots: services.machines.keyslotsOn,
  socketAt: services.machines.socketAt,
  whyNotLoggedIn: () => services.machines.tunnels.lastLoginRefusal,
  thenConnections: thenConnections,
  limaChoice: (onReady) => LimaSteps(
    onReady: onReady,
    lima: services.machines.lima,
    tunnels: services.machines.tunnels,
    openTerminal: services.sessions.openTerminal,
    trying: services.machines.tryMachine,
    only: kept?.vm,
    watched: {
      for (final each in services.machines.all)
        if (each.isLima && each != kept) each.vm: each.name,
    },
    record: (vm, line, said) => services.operations.run(
      title: 'In $vm: $line',
      machine: vm,
      output: Stream<String>.fromIterable(<String>[line, if (said.trim().isNotEmpty) said.trimRight()]),
    ),
  ),
  // Every line that runs in a WSL distribution is kept in the operations record, as it ran.
  wslSteps: (onReady) => WslSteps(
    onReady: onReady,
    record: (distribution, line, said) => services.operations.run(
      title: 'In $distribution: $line',
      machine: distribution,
      output: Stream<String>.fromIterable(<String>[line, if (said.trim().isNotEmpty) said.trimRight()]),
    ),
  ),
);
