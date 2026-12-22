import 'dart:async';

import 'package:flutter/material.dart';
import 'package:porelo_frontend/client.dart';

import '../../app/fleet_model.dart';
import '../../app/forge_connection.dart';
import '../../app/forge_key_check.dart';
import '../../app/forge_projects.dart';
import '../../app/forge_records.dart';
import '../../app/machines.dart';
import '../../app/organization_source.dart';
import '../../app/vault.dart';
import '../forges_page.dart';
import '../organization_token_words.dart';

/// Every forge set up here: where the repositories are, each reached with a token kept in this computer's keychain.
/// The vault of the machine shown is read for it too, since the forges it already holds are listed from it.
class ForgesPageView extends StatelessWidget {
  /// Constructor taking what the page lists and the ports it acts through.
  const ForgesPageView({
    required this.machines,
    required this.vault,
    required this.forges,
    required this.records,
    required this.organization,
    required this.usedBy,
    required this.keyCheck,
    required this.tokenVault,
    required this.openMachine,
    required this.openForge,
    super.key,
  });

  /// The machines watched; the one shown holds the credentials listed.
  final Machines machines;

  /// The vault of the machine shown.
  final Vault vault;

  /// The forges set up here.
  final ForgeConnection forges;

  /// What the forges are known to hold.
  final ForgeRecords records;

  /// The organization this computer reads, or null where it reads none.
  final Organization? organization;

  /// The repositories of the watched machines' projects on a forge.
  final List<String> Function(ForgeEntry entry) usedBy;

  /// Checks a forge's key.
  final ForgeKeyCheck? keyCheck;

  /// The selected machine's vault, where a forge's token is stored.
  final ForgeTokenVault Function() tokenVault;

  /// Opens the page of a machine.
  final void Function(Machine machine) openMachine;

  /// Opens a forge's repositories.
  final void Function(ForgeEntry entry) openForge;

  @override
  Widget build(BuildContext context) {
    final fleet = machines.watching(machines.current);
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[?fleet, vault]),
      builder: (context, _) => ForgesPage(
        forges: forges,
        held: vault.about == machines.current.name
            ? vault.state?.records ?? const <CredentialRecord>[]
            : const <CredentialRecord>[],
        heldOn: machines.current.name,
        organizationForge: organizationForgeAddress(organization?.view),
        kept: records,
        watched: [
          for (final machine in machines.all)
            if (machines.watching(machine) != null) machine.name,
        ],
        usedBy: usedBy,
        onMachine: (name) {
          final machine = machines.all.where((machine) => machine.name == name).firstOrNull;
          if (machine != null) openMachine(machine);
        },
        onOpen: openForge,
        keyCheck: keyCheck,
        tokenVault: tokenVault(),
      ),
    );
  }
}

/// One forge's repositories, as a page.
class ForgePageView extends StatelessWidget {
  /// Constructor taking what the page lists and the ports it acts through.
  const ForgePageView({
    required this.machines,
    required this.records,
    required this.forges,
    required this.machineAtOpen,
    required this.usedBy,
    required this.usedOn,
    required this.usedOnAt,
    required this.tokenVault,
    required this.goBack,
    required this.openMachine,
    required this.openProject,
    required this.startInDefault,
    required this.startWorkIn,
    super.key,
  });

  /// The machines watched; the one shown is the one the page reads and acts on.
  final Machines machines;

  /// What the forges are known to hold.
  final ForgeRecords records;

  /// The forges set up here.
  final ForgeConnection forges;

  /// The machine that was shown when the page opened, where work started from it goes.
  final Machine machineAtOpen;

  /// The repositories of the watched machines' projects on a forge.
  final List<String> Function(ForgeEntry entry) usedBy;

  /// The watched machines on which a repository is worked on.
  final List<String> Function(String fullName) usedOn;

  /// The watched machines on which a repository of a forge is worked on.
  final List<String> Function(ForgeEntry entry, String fullName) usedOnAt;

  /// The selected machine's vault, where a forge's token is stored.
  final ForgeTokenVault Function() tokenVault;

  /// Goes back to the forges.
  final VoidCallback goBack;

  /// Opens the page of a machine.
  final void Function(Machine machine) openMachine;

  /// Opens the project that works on a repository of a forge.
  final void Function(ForgeEntry entry, String fullName) openProject;

  /// Starts work in the default project, on the machine selected.
  final Future<void> Function() startInDefault;

  /// Starts work in a project, on the machine selected.
  final Future<void> Function(String project) startWorkIn;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[
        for (final machine in machines.all) ?machines.watching(machine),
        records,
      ]),
      builder: (context, _) {
        final fleet = machines.watching(machines.current);
        return ForgePage(
          onBack: goBack,
          notKnown: (host) => [
            for (final MapEntry(key: (_, known), :value) in records.problems.entries)
              if (known == host) value,
          ],
          onMachine: (name) {
            final machine = machines.all.where((machine) => machine.name == name).firstOrNull;
            if (machine != null) openMachine(machine);
          },
          forges: forges,
          usedBy: usedBy,
          usedOn: usedOn,
          inDefault: (fullName) => (fleet?.projects ?? const <ProjectOnScreen>[])
              .where((each) => each.name == defaultProject)
              .any(
                (each) =>
                    each.project.repositoryStates.any((repository) => fullNameOf(repository.upstream) == fullName),
              ),
          // The fleet when it changed: a reconnect meanwhile replaces the one this page was built with.
          onDefaultChanged: () => unawaited(machines.watching(machines.current)?.refresh(quietly: true)),
          machine: fleet?.reachability == Reachability.connected ? fleet?.backend : null,
          fleet: fleet,
          machineName: machines.current.name,
          tokenVault: tokenVault(),
          onOpenProject: openProject,
          usedOnAt: usedOnAt,
          onStartWork: (project) {
            machines.select(machineAtOpen);
            return project == defaultProject ? startInDefault() : startWorkIn(project);
          },
        );
      },
    );
  }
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
