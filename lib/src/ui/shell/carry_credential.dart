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
/// window still shows [machine] with these [tools]; [notWatchedYet] tells the person that nothing was done.
Future<void> carryCredentialTo(
  BuildContext context, {
  required Machine machine,
  required MachineTools tools,
  required Provider provider,
  required Machines machines,
  required CarryingBackend Function() thisComputer,
  required bool Function() stillWatching,
  required VoidCallback notWatchedYet,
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

  await showCarryCredential(
    context,
    provider: provider,
    hostName: machine.name,
    sources: () async {
      final on = await ready();
      final vault = await on.credentials();
      final agents = await on.agentsOn();
      List<ImportableCredential>? importable;
      try {
        importable = await on.importableCredentials();
      } on Object {
        // An older Porelo, or one whose listing failed: the agents' own findings stand in, and the vault's entries
        // still show.
        importable = null;
      }
      return sourcesFor(provider, vault: vault, agents: agents.agents, importable: importable);
    },
    carry: (source, {required replace}) async {
      return carry(here: await ready(), host: receiver, source: source, provider: provider.name, replace: replace);
    },
  );
  if (!stillWatching()) return;
  // What the host holds now decides which providers it reads as authenticated.
  await tools.run(() => tools.authentication.look(host));
}
