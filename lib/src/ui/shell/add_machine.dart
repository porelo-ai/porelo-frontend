import 'package:material_ui/material_ui.dart';

import '../../app/add_machine.dart';
import '../../app/desk.dart';
import '../../app/host_keys.dart' show SshHostKeys;
import '../../app/host_runs.dart';
import '../../app/host_token_sources.dart';
import '../../app/lima_setup.dart';
import '../../app/machine_installer.dart';
import '../../app/machines.dart';
import '../../app/organization_server.dart';
import '../../app/server_first_login.dart' show tryRootLoginWithCard;
import '../../app/server_setup.dart';
import '../../app/this_computer.dart' show operatingSystemVersion;
import '../../app/wsl.dart';
import '../../app/wsl_setup.dart';
import '../add_machine_wizard.dart';
import '../other_account_dialog.dart';
import '../shell_services.dart';
import '../unlock_terminal.dart';
import 'server_identity.dart';

/// Opens *Add a machine*, from every way there is to it.
class AddMachineOpener {
  /// Constructor taking the window's services, what sets an organization's servers up, and what brings an identity back.
  /// [token] is the step that hands a machine its forge token and [onUnlock] opens this computer's vault, null where it
  /// has none.
  const AddMachineOpener({
    required this.services,
    required this.hostRuns,
    required this.identity,
    required this.token,
    required this.onUnlock,
    required this.record,
  });

  /// The window's services.
  final ShellServices services;

  /// The setups of servers.
  final HostRuns hostRuns;

  /// Brings a server's identity back.
  final ServerIdentity identity;

  /// Makes the step that hands a machine its forge token.
  final HostTokenStep Function(String host) token;

  /// Opens this computer's vault.
  final VoidCallback? onUnlock;

  /// Keeps a command that ran on a machine, with what it said, in the operations record.
  final void Function(String on, String line, String said) record;

  /// Asks for a machine and answers it once it can be watched, or null where the wizard was left before.
  ///
  /// It opens at this computer where [here] says so, or in the VM of [kept], which is on the list already. For an
  /// organization's server it opens with [machineName] filled in, or with what [startingOver] was started with, which is
  /// let go only once a new setup starts.
  Future<Machine?> open(
    BuildContext context, {
    bool here = false,
    Machine? kept,
    String? machineName,
    HostPreparation? startingOver,
  }) async {
    final machines = services.machines;
    final settings = services.settings;
    final record = startingOver?.record;
    final host = record?.hostName ?? machineName;
    final adding = AddMachine(
      place: !here && kept == null
          ? MachinePlace.overSsh
          : desk.isMac || desk.isWindows
          ? MachinePlace.here
          : MachinePlace.thisLinux,
      // As the side bar lists them, but for an entry that Porelo is set up for now.
      taken: [
        for (final each in listedMachines(machines))
          if (each.name != kept?.name && !machines.lacksPorelo(each)) each.name,
      ],
      withoutPorelo: [
        for (final each in listedMachines(machines))
          if (each.name != kept?.name && machines.lacksPorelo(each)) each.name,
      ],
      setAside: machines.namesSetAside.where((each) => each != kept?.name),
    );
    if (host != null) {
      adding.takeKept({
        'use': MachineUse.organization.name,
        'organizationMachine': host,
        'host': record?.givenAddress ?? '',
        if (record?.preparationSettings.people case final people?) 'people': '$people',
      });
    }
    final installer = MachineInstaller(
      trying: machines.tryMachine,
      countKeyslots: machines.keyslotsOn,
      tunnels: machines.tunnels,
    );
    try {
      return await showDialog<Machine>(
        context: context,
        barrierDismissible: false,
        builder: (_) => AddMachineWizard(
          adding: adding,
          desk: desk,
          onMachine: installer.onMachine,
          inTheVm: installer.inTheVm,
          limaSetup: _limaSetup,
          organizationServer: hostRuns.hostAccess == null ? null : () => _organizationServer(startingOver, machineName),
          onServer: _terminalOnTheServer,
          onUnlock: onUnlock,
          openTerminal: services.sessions.openTerminal,
          watchedVms: {
            for (final each in machines.all)
              if (each.isLima && each.name != kept?.name) each.vm,
          },
          wsl: desk.isWindows
              ? (
                  wsl: machines.wsl,
                  setupFor: (distribution) => _wslSetup(machines.wsl, distribution),
                  install: installer.inWsl,
                  watched: {
                    for (final each in machines.all)
                      if (each.kind == 'wsl' && each.name != kept?.name && !machines.lacksPorelo(each))
                        each.distribution,
                  },
                  // This computer's page said it of the first before it opened the wizard here.
                  told: {if (here) ?machines.porelosElsewhere.firstOrNull?.vm},
                )
              : null,
          askForTheOtherAccount: (context, {required name, required distribution}) =>
              askForTheOtherAccount(context, machines: machines, name: name, distribution: distribution),
          left: kept == null
              ? settings.setupDraft
              : {
                  'place': MachinePlace.here.name,
                  'name': kept.name,
                  'vm': kept.vm,
                  'distribution': kept.distribution,
                  'step': AddStep.gets.name,
                },
          goesOn: kept != null,
          keep: settings.setSetupDraft,
        ),
      );
    } finally {
      adding.dispose();
    }
  }

  LimaSetup _limaSetup() {
    final machines = services.machines;
    late final LimaSetup setup;
    return setup = LimaSetup(
      lima: machines.lima,
      trying: machines.tryMachine,
      wayIn: limaWayIn(machines.tunnels, machines.lima),
      record: (line, said) => record(setup.chosen ?? setup.vmName, line, said),
    );
  }

  WslSetup _wslSetup(Wsl wsl, String distribution) => WslSetup(
    distribution: distribution,
    operatingSystemVersion: operatingSystemVersion,
    wsl: wsl,
    answers: Machines.daemonAnswers,
    record: (line, said) => record(distribution, line, said),
  );

  OrganizationServer _organizationServer(HostPreparation? startingOver, String? machineName) {
    final keys = SshHostKeys();
    return OrganizationServer(
      trusts: keys.holds,
      token: token,
      setup: ServerSetup(
        access: hostRuns.hostAccess,
        runs: hostRuns,
        settings: services.settings,
        knownWithAnother: keys.knownWithAnother,
        forgetOldKey: keys.forget,
        // The card key is in the agent, never in a file here: ssh is told to offer that key alone.
        rootLogin: tryRootLoginWithCard,
        bringIdentity: identity.bring,
        chooseKeePassXc: identity.chooseKeePassXc,
        machineName: machineName,
        startingOver: startingOver,
      ),
    );
  }

  /// The provider's first login, in a terminal on this computer: the person types there, the window never does.
  Future<void> _terminalOnTheServer(BuildContext context, List<String> command) => runInATerminal(
    context,
    title: 'A terminal on the server',
    explanation:
        'This logs in with your login there, trusting only the SSH host key that was compared. Paste the line there, and '
        'close the terminal once it is done.',
    machine: Machine.local(),
    command: command,
    open: services.sessions.openTerminal,
  );
}
