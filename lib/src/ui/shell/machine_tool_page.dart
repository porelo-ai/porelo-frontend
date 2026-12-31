import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app/commands.dart';
import '../../app/fleet_backend.dart';
import '../../app/fleet_model.dart';
import '../../app/machine_tools.dart';
import '../../app/machine_functions.dart';
import '../../app/machines.dart';
import '../../app/shell_model.dart';
import '../agents_view.dart';
import '../authentication_view.dart';
import '../connections_view.dart';
import '../destinations_view.dart';
import '../filtered_list_section.dart';
import '../host_readiness_view.dart';
import '../credentials_blocks.dart';
import '../installation_page.dart';
import '../../app/installation_commands.dart';
import '../pick_a_file.dart';

import 'package:porelo_frontend/client.dart';

import '../../app/connections.dart';

/// One of [machine]'s tool pages, as [fleet], which watches it, reads it.
class MachineToolPage extends StatelessWidget {
  /// The page of [section] of [machine] under [head], with the card [destinationsKey] the page scrolls to, the
  /// groups it opens, and the actions it hands back.
  const MachineToolPage({
    required this.machine,
    required this.fleet,
    required this.section,
    required this.tools,
    required this.head,
    required this.vaultPart,
    required this.adapters,
    required this.adaptersRead,
    required this.destinationsKey,
    required this.opensAgents,
    required this.opensProviders,
    required this.readAgain,
    required this.keysAt,
    required this.pick,
    required this.onAddConnection,
    required this.onStoreInATerminal,
    required this.onSendAKey,
    required this.onInstallAgent,
    required this.onRevealProviders,
    required this.onImport,
    required this.onSignIn,
    required this.onCarry,
    required this.onCheckAgain,
    required this.onReadInstallation,
    this.person,
    this.onInstallationAct,
    this.onInstallationGo,
    this.onRestartDistribution,
    super.key,
  });

  /// The machine whose page is shown.
  final Machine machine;

  /// What watches the machine.
  final FleetModel fleet;

  /// Which of the machine's pages is shown.
  final MachineSection section;

  /// The machine's tools.
  final MachineTools tools;

  /// The page's head.
  final LeafHead head;

  /// The machine's vault and what can be done with it.
  final VaultPart Function() vaultPart;

  /// The machine's adapters as last read, or null where they were not.
  final List<AdapterInfo>? Function() adapters;

  /// Says when [adapters] may have changed.
  final Listenable adaptersRead;

  /// Where the destinations card stands, made where none is yet.
  final GlobalKey Function() destinationsKey;

  /// What opens the agents' group.
  final GroupOpener opensAgents;

  /// What opens the providers' group.
  final GroupOpener opensProviders;

  /// How often the destinations were asked to be read again.
  final int readAgain;

  /// The folder of this computer's SSH keys.
  final String keysAt;

  /// Picks a file on this computer.
  final PickAFile pick;

  /// Adds a connection on the machine.
  final VoidCallback onAddConnection;

  /// Stores a connection's credential in a terminal on the machine; offered only where `porelo` runs there.
  final VoidCallback onStoreInATerminal;

  /// Sends a key to the machine; offered only where `porelo` runs there.
  final Future<String?> Function({String? file, String? pasted}) onSendAKey;

  /// Installs an agent on the machine; null where nothing reaches a shell there.
  final VoidCallback? onInstallAgent;

  /// Scrolls to the providers' cards.
  final VoidCallback onRevealProviders;

  /// Imports the API key an agent of the machine holds for a provider.
  final void Function(String agent, Provider provider) onImport;

  /// Opens the sign-in of an agent on the machine.
  final void Function(Agent agent) onSignIn;

  /// Carries a provider's credential from this computer to the machine.
  final void Function(Provider provider)? onCarry;

  /// Reads the machine's readiness again.
  final VoidCallback onCheckAgain;

  /// Reads the machine's installation again.
  final VoidCallback onReadInstallation;

  /// The login of the person on this computer, for the console line of an install; null where not known.
  final String? person;

  /// Asks the plan of a change of the machine's installation; null where nothing here runs its entry.
  final void Function(InstallationAction action)? onInstallationAct;

  /// Starts the planned change, with the administrator's password where needed.
  final void Function(String? password)? onInstallationGo;

  /// Restarts the WSL distribution after a run that touched its set-up, after its own question.
  final VoidCallback? onRestartDistribution;

  @override
  Widget build(BuildContext context) {
    final backend = fleet.backend;
    switch (section) {
      case MachineSection.credentials:
        final storesHere = onTheMachine(machine, const ['porelo'], terminal: false) != null;
        return ListenableBuilder(
          listenable: adaptersRead,
          builder: (context, _) => ConnectionsView(
            head: head,
            connections: tools.connections,
            vaultPart: vaultPart(),
            adapters: adapters(),
            onAdd: onAddConnection,
            onRemove: (record) => unawaited(tools.run(() => tools.connections.remove(backend, record))),
            onRemoveWhatIsLeft: () => unawaited(tools.run(() => tools.connections.removeWhatIsLeft(backend))),
            onStoreInATerminal: storesHere ? onStoreInATerminal : null,
            onSendAKey: storesHere ? onSendAKey : null,
            keysAt: keysAt,
            pick: pick,
            destinations: KeyedSubtree(
              key: destinationsKey(),
              child: DestinationsDialog(
                key: ObjectKey(backend),
                backend: backend,
                embedded: true,
                filter: head.filter,
                answering: fleet.reachability == Reachability.connected,
                readAgain: readAgain,
              ),
            ),
          ),
        );
      case MachineSection.agents:
        final hasProviders = hasPart(fleet, MachinePart.providers);
        return AgentsView(
          head: head,
          inventory: tools.inventory,
          opener: opensAgents,
          onInstall: onInstallAgent,
          subtitle: hasProviders
              ? '${AgentsView.countWords(tools.inventory)} · ${AuthenticationView.countWords(tools.authentication)}'
              : AgentsView.countWords(tools.inventory),
          providers: !hasProviders
              ? null
              : Command(
                  id: 'machine.providers',
                  label: 'Providers on this machine',
                  group: 'Machine',
                  run: onRevealProviders,
                ),
          providerRows: !hasProviders
              ? null
              : AuthenticationView(
                  opener: opensProviders,
                  authentication: tools.authentication,
                  filter: head.filter,
                  reads: machine.isThisComputer
                      ? ImportReads.thisComputer
                      : machine.kind == 'wsl'
                      ? ImportReads.wsl
                      : ImportReads.host,
                  // A list that was not read names nobody.
                  agents: tools.inventory.problem == null ? tools.inventory.agents : const <Agent>[],
                  onImport: onImport,
                  onSignIn: onSignIn,
                  onCarry: machine.isThisComputer || machine.kind == 'wsl' || backend is! CarriesCredentials
                      ? null
                      : onCarry,
                ),
        );
      case MachineSection.health:
        return HostReadinessView(
          head: head,
          readiness: tools.readiness,
          machine: machine.name,
          onCheckAgain: onCheckAgain,
          cleanUp: tools.cleanUp,
          onLookForLeftovers: () => tools.run(() => tools.cleanUp.look(backend)),
          onRemoveLeftovers: (shown) async {
            // The machine may be forgotten while the question is open.
            if (tools.released) return;
            await tools.run(() async {
              await tools.cleanUp.remove(backend, shown);
              await tools.readiness.look(backend);
            });
          },
        );
      case MachineSection.installation:
        return InstallationPage(
          machine: machine,
          installation: tools.installation,
          head: head,
          onReadAgain: onReadInstallation,
          person: machine.isThisComputer ? person : null,
          run: tools.installation.run,
          onAct: onInstallationAct,
          onGo: onInstallationGo,
          onRestartDistribution: machine.kind == 'wsl' ? onRestartDistribution : null,
        );
      case MachineSection.tasks:
      case MachineSection.projects:
      case MachineSection.managing:
      case MachineSection.console:
        return const SizedBox.shrink();
    }
  }
}
