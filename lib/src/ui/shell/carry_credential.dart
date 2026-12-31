import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';

import '../../app/credential_carry.dart';
import '../../app/fleet_backend.dart';
import '../../app/machine_tools.dart';
import '../../app/machines.dart';
import '../carry_credential_dialog.dart';

/// Carries one of this computer's credentials for [provider] to [machine]'s vault, porelo to porelo.
///
/// [thisComputer] makes this computer's own daemon, asked afresh over its own socket; [stillWatching] says whether the
/// window still shows [machine] with these [tools]; [notWatchedYet] tells the person that nothing was done. [signIn] opens
/// the sign-in of an agent on [machine], where the person chose that in place of a subscription sign-in that stays here.
Future<void> carryCredentialTo(
  BuildContext context, {
  required Machine machine,
  required MachineTools tools,
  required Provider provider,
  required Machines machines,
  required CarryingBackend Function() thisComputer,
  required bool Function() stillWatching,
  required VoidCallback notWatchedYet,
  required Future<void> Function(String agent, String label) signIn,
}) async {
  final watched = machines.watching(machine)?.backend;
  if (watched == null || watched is! CarriesCredentials) return notWatchedYet();
  final FleetBackend host = watched;
  final receiver = watched as CarriesCredentials;
  // This computer's own daemon, asked afresh over its own socket: a watched entry found by name could be a host
  // of that name, and one still connecting has nothing open to ask.
  final here = thisComputer();
  var opened = false;
  Future<CarryingBackend> ready() async {
    if (!opened) {
      await here.open();
      opened = true;
    }
    return here;
  }

  final chosen = await showCarryCredential(
    context,
    provider: provider,
    hostName: machine.name,
    offers: () async {
      final on = await ready();
      // Neither list keeps the vault's entries from showing: one that was not read is said as that, never as empty.
      final held = _orNull(on.importableCredentials);
      final hostAgents = _orNull(host.agentsOn);
      final vault = await on.credentials();
      final agents = await on.agentsOn();
      return offersFor(
        provider,
        hostName: machine.name,
        vault: vault,
        agents: agents.agents,
        held: await held,
        hostAgents: (await hostAgents)?.agents,
      );
    },
    carry: (source, {required replace, required wanted, required handing}) async => carry(
      here: await ready(),
      host: receiver,
      source: source,
      provider: provider.name,
      replace: replace,
      wanted: wanted,
      handing: handing,
    ),
  );
  if (!stillWatching()) return;
  // What the host holds now decides which providers it reads as authenticated.
  final looked = tools.run(() => tools.authentication.look(host));
  if (chosen != null) await signIn(chosen.agent, chosen.agentLabel);
  await looked;
}

/// What [read] answers, or null where it failed.
Future<T?> _orNull<T>(Future<T> Function() read) async {
  try {
    return await read();
  } on Object {
    return null;
  }
}
