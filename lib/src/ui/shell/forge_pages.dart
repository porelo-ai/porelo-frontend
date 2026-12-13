import 'package:flutter/material.dart';

import '../../app/fleet_model.dart';
import '../../app/forge_connection.dart';
import '../../app/forge_key_check.dart';
import '../../app/forge_projects.dart';
import '../../app/forge_records.dart';
import '../../app/machine_tools.dart';
import '../../app/machines.dart';
import '../../app/organization_source.dart';
import '../../app/session.dart';
import '../../app/settings.dart';
import '../../app/vault.dart';
import '../forges_page.dart';
import '../page_explanation.dart';
import '../page_words.dart';
import 'explained.dart';
import 'forges_views.dart';

/// The selected machine's vault, where a forge's token is stored: whether [fleet], the machine's list, answers, and
/// once a terminal a token was typed in closed, the machine's credentials read again through [toolsFor], unless
/// [stillWatching] says its tools were left.
ForgeTokenVault forgeTokenVaultOf({
  required Machines machines,
  required FleetModel? fleet,
  required OpenTerminal? open,
  required MachineTools Function(Machine machine) toolsFor,
  required bool Function(Machine machine, MachineTools tools) stillWatching,
}) => ForgeTokenVault(
  machine: machines.current,
  answers: fleet?.reachability == Reachability.connected,
  backend: fleet?.reachability == Reachability.connected ? fleet?.backend : null,
  open: open,
  afterStore: () async {
    final machine = machines.current;
    final fleet = machines.watching(machine);
    final tools = toolsFor(machine);
    if (fleet == null || !stillWatching(machine, tools)) return;
    await tools.run(() => tools.vault.lookAt(fleet.backend, machine.name));
  },
);

/// Every forge set up here, as a page beside Machines and Projects, with the words about it.
Widget forgesPageOf({
  required Settings settings,
  required Machines machines,
  required Vault vault,
  required ForgeConnection forges,
  required ForgeRecords records,
  required Organization? organization,
  required List<String> Function(ForgeEntry entry) usedBy,
  required ForgeKeyCheck? keyCheck,
  required ForgeTokenVault Function() tokenVault,
  required void Function(Machine machine) openMachine,
  required void Function(ForgeEntry entry) openForge,
}) => ExplainedPage(
  id: 'forges',
  title: 'Central forges',
  settings: settings,
  parts: const <({String title, String words})>[
    (
      title: 'What is in Central forges?',
      words: 'Where your repositories are, each reached with a token kept in this computer\'s keychain.',
    ),
  ],
  page: ForgesPageView(
    machines: machines,
    vault: vault,
    forges: forges,
    records: records,
    organization: organization,
    usedBy: usedBy,
    keyCheck: keyCheck,
    tokenVault: tokenVault,
    openMachine: openMachine,
    openForge: openForge,
  ),
);

/// One forge's repositories, as a page, with the words about it. [addressOf] is a project's address as last read.
Widget forgePageOf({
  required Settings settings,
  required Machines machines,
  required ForgeRecords records,
  required ForgeConnection forges,
  required String Function(String project) addressOf,
  required List<String> Function(ForgeEntry entry) usedBy,
  required ForgeTokenVault Function() tokenVault,
  required void Function() goBack,
  required void Function(Machine machine) openMachine,
  required void Function(ForgeEntry entry, String fullName) openProject,
  required Future<void> Function() startInDefault,
  required Future<void> Function(String project) startWorkIn,
}) => PageExplanationScope(
  title: '',
  id: 'forge',
  settings: settings,
  parts: pageWords['forge']!,
  child: ForgePageView(
    machines: machines,
    records: records,
    forges: forges,
    machineAtOpen: machines.current,
    usedBy: usedBy,
    usedOn: (fullName) => machinesWorkingOn(machines, fullName, addressOf: addressOf),
    usedOnAt: (entry, fullName) => machinesWorkingOnAt(machines, entry, fullName, addressOf: addressOf),
    tokenVault: tokenVault,
    goBack: goBack,
    openMachine: openMachine,
    openProject: openProject,
    startInDefault: startInDefault,
    startWorkIn: startWorkIn,
  ),
);

/// Opens the project that works on the repository called [fullName] of [entry]'s forge, asking on which machine
/// where several do.
Future<void> openProjectOfRepository(
  BuildContext context,
  ForgeEntry entry,
  String fullName, {
  required Machines machines,
  required String Function(String project) addressOf,
  required void Function(Machine machine, String project) openPageProject,
}) async {
  final matches = projectsOfRepository(machines, entry, fullName, addressOf: addressOf);
  if (matches.isEmpty) return;
  final chosen = matches.length == 1 ? matches.single : await askWhichMachineProject(context, matches);
  if (chosen != null && context.mounted) openPageProject(chosen.machine, chosen.project.name);
}
