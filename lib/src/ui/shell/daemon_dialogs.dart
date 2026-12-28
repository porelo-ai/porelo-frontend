import 'package:flutter/material.dart';

import '../unlock_terminal.dart';
import '../package_install_dialog.dart';
import '../../app/agent_inventory.dart';
import '../../app/package_install.dart';
import '../../app/daemon_life.dart';
import '../../app/desk.dart';
import '../../app/lima_setup.dart';
import '../../app/machines.dart';
import '../../app/operations.dart' show FailedSaying;
import '../../app/tunnel.dart';
import '../../app/vm_life.dart';
import '../lima_machine.dart';
import '../machine_switcher.dart';
import '../shell_services.dart';
import '../this_computer_wizard.dart';
import '../tokens.dart';
import '../wsl_machine.dart';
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
    record: (line, said, problem) => _record(services, machine.name, line, said, problem: problem),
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

/// Asks for another machine to watch, with what [services] give the wizard; [starting] starts the daemon of a machine
/// the dialog asks about, [only] limits the kinds offered and [thenConnections] is called where the wizard goes on to
/// the machine's connections. [setUpHere] opens the wizard that sets this computer up, in the VM or distribution chosen.
Future<Machine?> askForAMachineWatchedBy(
  BuildContext context,
  ShellServices services, {
  required MachineKind? only,
  required Future<Started> Function(Machine) starting,
  required void Function() thenConnections,
  required void Function(String? linux) setUpHere,
  String server = '',
}) => askForAMachine(
  only: only,
  wslLast: !services.machines.poreloIsInstalledHere,
  server: server,
  context,
  // As the side bar lists them: this machine is listed though nothing was saved for it.
  taken: listedMachines(services.machines).map((each) => each.name),
  trying: services.machines.tryMachine,
  starting: starting,
  hostKeys: services.machines.hostKeys,
  setup: services.machines.setup,
  card: services.identity?.core.show,
  workUser: services.settings.workUser,
  draft: services.settings.setupDraft,
  remember: services.settings.setSetupDraft,
  openTerminal: services.sessions.openTerminal,
  countKeyslots: services.machines.keyslotsOn,
  socketAt: services.machines.socketAt,
  whyNotLoggedIn: () => services.machines.tunnels.lastLoginRefusal,
  thenConnections: thenConnections,
  limaChoice: (onReady, layout) => LimaSteps(
    onReady: onReady,
    layout: layout,
    setupFor: () => _limaSetup(services),
    onSetUp: setUpHere,
    watched: _watchedVms(services),
  ),
  wslSteps: (onReady, layout) =>
      WslSteps(onReady: onReady, layout: layout, onSetUp: setUpHere, wsl: services.machines.wsl),
);

/// Sets Porelo up on this computer, step by step, and answers the machine to watch, or null where it was left before.
/// [linux] is the Lima VM or the WSL distribution chosen already, [kept] a machine on the list whose VM it is set up in.
Future<Machine?> setUpThisComputer(BuildContext context, ShellServices services, {String? linux, Machine? kept}) {
  // As the side bar lists them, but for the entry this computer's Porelo takes the place of.
  final taken = [
    for (final each in listedMachines(services.machines))
      if (!services.machines.lacksPorelo(each)) each.name,
  ];
  return showDialog<Machine>(
    context: context,
    barrierDismissible: false,
    builder: (context) => desk.isWindows
        ? WslWizard(
            taken: taken,
            distribution: linux,
            wsl: services.machines.wsl,
            openTerminal: services.sessions.openTerminal,
            record: (distribution, line, said) => _record(services, distribution, line, said),
          )
        : LimaWizard(
            taken: taken,
            vm: linux,
            kept: kept,
            openTerminal: services.sessions.openTerminal,
            watched: {
              for (final MapEntry(:key, :value) in _watchedVms(services).entries)
                if (value != kept?.name) key,
            },
            setupFor: () => _limaSetup(services),
          ),
  );
}

/// The Lima VMs on the list, each with the name it is listed under.
Map<String, String> _watchedVms(ShellServices services) => {
  for (final each in services.machines.all)
    if (each.isLima) each.vm: each.name,
};

LimaSetup _limaSetup(ShellServices services) {
  late final LimaSetup setup;
  return setup = LimaSetup(
    lima: services.machines.lima,
    trying: services.machines.tryMachine,
    wayIn: limaWayIn(services.machines.tunnels, services.machines.lima),
    record: (line, said) => _record(services, setup.chosen ?? setup.vmName, line, said),
  );
}

/// Every requested command is kept in the operations record, with its failure where one was read.
void _record(ShellServices services, String on, String line, String said, {String? problem}) =>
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
  record: (line, said) => _record(services, machine.name, line, said),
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
