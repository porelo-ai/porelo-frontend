import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../app/fleet_model.dart';
import '../../app/machines.dart';
import '../../app/vault.dart';
import '../../app/vault_unlock.dart';
import '../vault_actions.dart';

/// The vault's controls in the title of [machine], which offer only what is done while [fleet] answers: shutting or
/// opening the store, opening it by its passphrase in a terminal, and making it there.
class MachineVaultButtons extends StatelessWidget {
  /// The controls of [machine]'s [vault], with the acts they start handed in.
  const MachineVaultButtons({
    required this.machine,
    required this.fleet,
    required this.vault,
    required this.actOnTheVault,
    required this.unlock,
    required this.make,
    super.key,
  });

  /// The machine whose vault it is.
  final Machine machine;

  /// What watches the machine.
  final FleetModel fleet;

  /// What the store and its devices say.
  final Vault vault;

  /// Opens or shuts the store of the machine given.
  final Future<void> Function(VaultAct act, Machine machine) actOnTheVault;

  /// Opens the store of the machine given by its passphrase in a terminal there.
  final Future<void> Function(Machine machine) unlock;

  /// Makes the store of the machine given in a terminal there.
  final Future<void> Function(Machine machine) make;

  @override
  Widget build(BuildContext context) => VaultButtons(
    vault: vault,
    onLock: fleet.reachability == Reachability.connected
        ? () => unawaited(actOnTheVault(vault.lockDoes, machine))
        : null,
    onOpenWithThePassphrase: fleet.reachability == Reachability.connected && unlockCommandFor(machine) != null
        ? () => unawaited(unlock(machine))
        : null,
    onMakeIt: fleet.reachability == Reachability.connected && makeCommandFor(machine) != null
        ? () => unawaited(make(machine))
        : null,
  );
}
