import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/commands.dart';
import '../../app/fleet_model.dart';
import '../../app/host_runs.dart';
import '../../app/machine_tools.dart';
import '../../app/machines.dart';
import '../../app/vault_unlock.dart';
import '../command_menu.dart';
import '../facts_page.dart';
import '../filtered_list_section.dart';
import '../host_give_up_view.dart';
import '../shell_services.dart';
import '../tokens.dart';
import '../vault_view.dart';

import 'package:porelo_frontend/client.dart';

import '../../app/vault_devices.dart' show sitsAtTheMachine;

/// [machine]'s vault, as [fleet], which watches it, reads it.
class MachineVaultPage extends StatelessWidget {
  /// The vault page of [machine] under [head], with [menu], the machine's own menu, of which only the vault's actions
  /// are drawn.
  const MachineVaultPage({
    required this.machine,
    required this.fleet,
    required this.tools,
    required this.head,
    required this.menu,
    required this.services,
    required this.hostRuns,
    required this.onGiveUp,
    required this.onUnlock,
    required this.onMake,
    required this.onGrant,
    super.key,
  });

  /// The machine whose vault is shown.
  final Machine machine;

  /// What watches the machine.
  final FleetModel fleet;

  /// The machine's tools, whose vault is read.
  final MachineTools tools;

  /// The page's head, drawn by the vault view.
  final LeafHead head;

  /// The machine's menu, of which the vault's own commands are taken.
  final List<Command> menu;

  /// What the frame renders and acts on.
  final ShellServices services;

  /// The hosts' runs, which say which identities this computer's vault keeps.
  final HostRuns hostRuns;

  /// Gives a host's kept identity up.
  final void Function(String host) onGiveUp;

  /// Opens this machine's vault here.
  final VoidCallback onUnlock;

  /// Makes this machine's vault here.
  final VoidCallback onMake;

  /// Hands a credential to this machine's vault.
  final ValueChanged<Credential> onGrant;

  @override
  Widget build(BuildContext context) {
    final backend = fleet.backend;
    final state = tools.vault.state;
    final commands = [
      // The vault's own menu holds only the vault's actions, so they stand in it rather than in a submenu of it.
      for (final command in menu)
        if (command.id.startsWith('vault.') && command.id != 'vault.show') command.inSubmenu(null),
    ];
    final primaryId = state?.exists == false
        ? 'vault.make'
        : state?.readable == false
        ? 'vault.passphrase'
        : null;
    final primary = commands.where((command) => command.id == primaryId).firstOrNull;
    return VaultView(
      key: const Key('vault-view'),
      vault: tools.vault,
      head: head,
      atTheMachine: sitsAtTheMachine(machine),
      actions: [
        if (primary != null)
          Tooltip(
            message: primary.unavailable ?? primary.label,
            child: FilledButton(
              key: Key(primary.id),
              onPressed: primary.available ? primary.run : null,
              child: Text(primary.label),
            ),
          ),
        const WaitingAction(label: 'Store an entry…'),
        CommandMenu(
          key: const Key('vault-actions'),
          commands: commands,
          tooltip: 'What can be done with this vault',
          highlight: services.shell.highlight,
          onShown: services.shell.shown,
        ),
      ],
      notes: [
        if (primary?.unavailable case final reason?) Text(reason),
        const Text('No value is shown, copied or logged.'),
        // Only this computer's vault keeps hosts' identities; a host given back already is given up from here.
        if (machine.isThisComputer)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.small),
            child: ListenableBuilder(
              listenable: hostRuns,
              builder: (context, _) => KeptHostIdentities(
                hosts: hostRuns.identitiesHere,
                problem: hostRuns.identitiesHereProblem,
                whyNot: hostRuns.whyNotGiveUp,
                onGiveUp: (host) => onGiveUp(host),
              ),
            ),
          ),
      ],
      onRevoke: (slot) => unawaited(tools.run(() => tools.vault.devices.revoke(backend, slot))),
      onUnlockHere: unlockCommandFor(machine) != null ? onUnlock : null,
      onMakeHere: makeCommandFor(machine) != null ? onMake : null,
      onGrant: onGrant,
    );
  }
}
