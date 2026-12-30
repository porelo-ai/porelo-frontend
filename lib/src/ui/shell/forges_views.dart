import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';

import '../../app/fleet_model.dart';
import '../../app/forge_key_check.dart';
import '../../app/forge_projects.dart';
import '../../app/forge_records.dart';
import '../../app/machines.dart';
import '../../app/organization_source.dart';
import '../../app/vault.dart';
import '../forges_page.dart';
import '../organization_token_words.dart';

/// A forge opened from *Central forges*: which it is, its address as a machine spells it, and the one machine its page
/// reads and acts on, whichever is shown meanwhile.
typedef OpenedForge = ({String host, String address, Machine machine});

/// The credentials [machine] holds, as [vault] last read them; null while it read none of that machine.
List<CredentialRecord>? heldOn(Machine machine, Vault vault) =>
    vault.about == machine.name ? vault.state?.records : null;

/// The machine called [name] among those listed, or null.
Machine? _named(Machines machines, String name) => machines.all.where((machine) => machine.name == name).firstOrNull;

/// Every forge the watched machines serve and the accounts of the machine shown name. That machine's vault is read for
/// it, since it holds the accounts.
class ForgesPageView extends StatelessWidget {
  /// Constructor taking what the page lists and the ports it acts through.
  const ForgesPageView({
    required this.machines,
    required this.vault,
    required this.records,
    required this.organization,
    required this.keyCheck,
    required this.tokenVault,
    required this.connect,
    required this.openForge,
    super.key,
  });

  /// The machines watched; the one shown holds the credentials listed.
  final Machines machines;

  /// The vault of the machine shown.
  final Vault vault;

  /// What the machines' adapters serve.
  final ForgeRecords records;

  /// The organization this computer reads, or null where it reads none.
  final Organization? organization;

  /// Checks a forge's key.
  final ForgeKeyCheck? keyCheck;

  /// Where an account of a forge is stored on a machine.
  final ForgeTokenVault Function(Machine machine) tokenVault;

  /// Connects a forge on a machine: the one at an address, or any.
  final Future<void> Function(Machine machine, {String? address}) connect;

  /// Opens a forge's repositories.
  final void Function(OpenedForge forge) openForge;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge(<Listenable>[for (final machine in machines.all) ?machines.watching(machine), vault]),
    builder: (context, _) {
      // This computer without a Porelo keeps no account and serves no forge: the page is another machine's there.
      final asked = [
        for (final machine in machines.all)
          if (machines.watching(machine) != null && !machines.lacksPorelo(machine)) machine,
      ];
      final none = machines.lacksPorelo(machines.current) && asked.isEmpty;
      final shown = machines.lacksPorelo(machines.current) && !none ? asked.first : machines.current;
      return ForgesPage(
        kept: records,
        watched: [for (final machine in asked) machine.name],
        shown: shown.name,
        held: none ? const [] : heldOn(shown, vault),
        vaultOpen: vault.state?.readable ?? false,
        whyNoAccounts: !none && vault.about == shown.name ? vault.problem : null,
        whyNoMachine: none ? noPoreloHere : null,
        onReadAccounts: none ? null : () => unawaited(tokenVault(shown).afterStore?.call()),
        organizationForge: organizationForgeAddress(organization?.view),
        keyCheck: keyCheck,
        vaultOf: (name) => switch (_named(machines, name)) {
          final machine? when asked.contains(machine) => tokenVault(machine),
          _ => null,
        },
        onConnect: ({address, machine}) async {
          final on = machine == null ? shown : _named(machines, machine);
          if (on != null) await connect(on, address: address);
        },
        onOpen: (forge, name) {
          if (_named(machines, name) case final machine?) {
            openForge((host: forge.host, address: forge.address, machine: machine));
          }
        },
      );
    },
  );
}

/// One forge's repositories on one machine, as a page.
class ForgePageView extends StatelessWidget {
  /// Constructor taking what the page lists and the ports it acts through.
  const ForgePageView({
    required this.machines,
    required this.forge,
    required this.records,
    required this.vault,
    required this.usedOn,
    required this.tokenVault,
    required this.connect,
    required this.goBack,
    required this.openProject,
    required this.startInDefault,
    required this.changesWaiting,
    super.key,
  });

  /// The machines watched.
  final Machines machines;

  /// The forge, and the machine the page reads and acts on.
  final OpenedForge forge;

  /// What the machines' adapters serve, which says under which forge an account stands in the list.
  final ForgeRecords records;

  /// The vault of that machine.
  final Vault vault;

  /// The watched machines on which a repository is worked on.
  final List<String> Function(ReachedRepository repository) usedOn;

  /// Where an account of the forge is stored on a machine.
  final ForgeTokenVault Function(Machine machine) tokenVault;

  /// Connects the forge at an address on a machine.
  final Future<void> Function(Machine machine, {String? address}) connect;

  /// Goes back to the forges.
  final VoidCallback goBack;

  /// Opens the project that works on a repository.
  final void Function(ReachedRepository repository) openProject;

  /// Starts work in the default project, on the machine selected.
  final Future<void> Function({String? repository}) startInDefault;

  /// Shows the changes waiting in a repository at a machine.
  final Future<void> Function(FleetModel fleet, Machine machine, ReachedRepository repository) changesWaiting;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge(<Listenable>[
      for (final machine in machines.all) ?machines.watching(machine),
      vault,
      records,
    ]),
    builder: (context, _) {
      final machine = forge.machine;
      final fleet = machines.watching(machine);
      final reached = fleet?.reachability == Reachability.connected ? fleet : null;
      final accounts = <CredentialRecord>[
        for (final each in centralForges(
          records.kept,
          [
            for (final each in machines.all)
              if (machines.watching(each) != null && !machines.lacksPorelo(each)) each.name,
          ],
          heldOn(machine, vault) ?? const <CredentialRecord>[],
          on: machine.name,
        ))
          if (each.host == forge.host) ...each.held,
      ];
      return ForgePage(
        host: forge.host,
        address: forge.address,
        machineName: machine.name,
        machine: reached?.backend,
        fleet: fleet,
        accounts: accounts.isEmpty
            ? ''
            : heldAccountsWords(accounts, machine.name, vaultOpen: vault.state?.readable ?? false),
        vault: fleet == null ? null : tokenVault(machine),
        chooseAdapter: () => connect(machine, address: forge.address),
        usedOn: usedOn,
        inDefault: (repository) => (fleet?.projects ?? const <ProjectOnScreen>[])
            .where((each) => each.name == defaultProject)
            .any((each) => each.project.repositoryStates.any((held) => isTheRepository(repository, held.upstream))),
        // The fleet when it changed: a reconnect meanwhile replaces the one this page was built with.
        onDefaultChanged: () => unawaited(machines.watching(machine)?.refresh(quietly: true)),
        onOpenProject: openProject,
        onStartWork: (repository) async {
          machines.select(machine);
          await startInDefault(repository: repository);
        },
        onChangesWaiting: reached == null ? null : (repository) => changesWaiting(reached, machine, repository),
        onBack: goBack,
      );
    },
  );
}

/// Asks on which machine to open a project that works on a repository, among [matches]; null where none is chosen.
Future<MachineProject?> askWhichMachineProject(BuildContext context, List<MachineProject> matches) =>
    showDialog<MachineProject>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Open the project on which machine?'),
        children: [
          for (final row in matches)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, row),
              child: Text('${row.project.label} on ${row.machine.name}'),
            ),
        ],
      ),
    );
