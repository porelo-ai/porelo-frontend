import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/host_check_run.dart';
import '../../app/host_keys.dart' show SshHostKeys;
import '../../app/host_runs.dart';
import '../../app/machines.dart';
import '../../app/server_first_login.dart' show tryRootLoginWithCard;
import '../../app/server_setup.dart';
import '../server_setup_wizard.dart';
import '../shell_services.dart';
import '../unlock_terminal.dart';
import '../../app/host_token_sources.dart';
import 'server_identity.dart';

/// Opens *Set up a machine*, with the check where the collection carried here holds one; [startingOver] opens it at
/// the key of that run, which is let go only once a new one starts. [token] is the wizard's step that hands a token on
/// and [onUnlock] opens this computer's vault, null where it has none.
Future<void> openPrepare(
  BuildContext context, {
  required ShellServices services,
  required HostRuns hostRuns,
  required HostTokenStep Function(String host) token,
  required VoidCallback? onUnlock,
  required ServerIdentity identity,
  String? machineName,
  HostPreparation? startingOver,
}) async {
  final carried = await HostCheckRun().carried();
  if (!context.mounted) return;
  final keys = SshHostKeys();
  final setup = ServerSetup(
    access: hostRuns.hostAccess,
    runs: hostRuns,
    settings: services.settings,
    hostCheck: carried.run,
    noCheckWhy: carried.why,
    knownWithAnother: keys.knownWithAnother,
    forgetOldKey: keys.forget,
    // The card key is in the agent, never in a file here: ssh is told to offer that key alone.
    rootLogin: tryRootLoginWithCard,
    bringIdentity: identity.bring,
    chooseKeePassXc: identity.chooseKeePassXc,
    machineName: machineName,
    startingOver: startingOver,
  );
  try {
    await showServerSetupWizard(
      context,
      setup: setup,
      openTerminal: (context, command) => _openServerTerminal(context, services, command),
      token: token,
      onUnlock: onUnlock,
    );
  } finally {
    setup.dispose();
  }
}

/// The provider's first login, in a terminal on this computer: the person types there, the window never does.
Future<void> _openServerTerminal(BuildContext context, ShellServices services, List<String> command) async {
  await runInATerminal(
    context,
    title: 'A terminal on the server',
    explanation:
        'This logs in with the account your provider gave you, trusting only the SSH host key you compared. Paste '
        'the line there, and close the terminal once it is done.',
    machine: Machine.local(),
    command: command,
    open: services.sessions.openTerminal,
  );
}
