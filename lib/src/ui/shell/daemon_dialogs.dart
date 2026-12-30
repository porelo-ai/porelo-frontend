import '../../app/porelo_setup.dart' show poreloAgents;

import 'package:material_ui/material_ui.dart';

import '../unlock_terminal.dart';
import '../package_install_dialog.dart';
import '../../app/agent_inventory.dart';
import '../../app/package_install.dart';
import '../../app/daemon_life.dart';
import '../../app/machines.dart';
import '../../app/operations.dart' show FailedSaying;
import '../../app/tunnel.dart';
import '../../app/vm_life.dart';
import '../shell_services.dart';
import '../tokens.dart';
import '../vm_life_dialog.dart';

/// Shows a requested start's progress, or asks before stopping this computer's listed Porelo VM or distribution.
Future<void> changeThisComputersVm(
  BuildContext context,
  ShellServices services,
  Machine machine, {
  required bool start,
}) {
  if (!services.machines.controlsVm(machine)) return Future<void>.value();
  final life = VmLife(
    machines: services.machines,
    machine: machine,
    start: start,
    record: (line, said, problem) => recordOn(services, machine.name, line, said, problem: problem),
  );
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => VmLifeDialog(life: life),
  );
}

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

/// Every requested command is kept in the operations record, with its failure where one was read.
void recordOn(ShellServices services, String on, String line, String said, {String? problem}) =>
    services.operations.run(title: 'In $on: $line', machine: on, output: _recorded(line, said, problem));

/// Asks which of Porelo's agents to install on [machine], out of those [inventory] does not have, and installs it;
/// [readAgain] reads [inventory] again. Closed while it runs, the installation goes on to its end.
Future<void> installAnAgentOn(
  BuildContext context,
  ShellServices services, {
  required Machine machine,
  required AgentInventory inventory,
  required Future<void> Function() readAgain,
}) {
  // An agent's package is named after the name the machine lists it under.
  bool has(String package) => inventory.agents.any((each) => 'porelo-agent-${each.name}' == package);
  final install = installationOn(
    context,
    services,
    machine: machine,
    offered: [
      for (final agent in poreloAgents)
        if (!has(agent.package)) agent,
    ],
    isThere: (package) async {
      await readAgain();
      return inventory.problem == null ? has(package) : null;
    },
  );
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => AgentInstallDialog(install: install),
  );
}

/// The installation of one of [offered] on [machine]: in a terminal over [context] where `sudo` may ask for a password,
/// and kept in the operations record. [isThere] reads the machine again and says whether it has a package.
PackageInstall installationOn(
  BuildContext context,
  ShellServices services, {
  required Machine machine,
  required List<PackageChoice> offered,
  required Future<bool?> Function(String package) isThere,
}) => PackageInstall(
  machine: machine,
  offered: offered,
  isThere: isThere,
  record: (line, said) => recordOn(services, machine.name, line, said),
  inATerminal: (command, shown) async {
    if (!context.mounted) return null;
    int? code;
    await runInATerminal(
      context,
      title: 'Install on ${machine.name}',
      explanation: 'Your password there is asked for where the machine wants one.',
      machine: machine,
      command: command,
      open: services.sessions.openTerminal,
      shownCommand: shown,
      completed: 'It is installed.',
      onExit: (exit) => code = exit,
    );
    return code;
  },
);

Stream<String> _recorded(String line, String said, String? problem) async* {
  yield line;
  if (said.trim().isNotEmpty) yield said.trimRight();
  if (problem != null) throw FailedSaying(problem);
}
