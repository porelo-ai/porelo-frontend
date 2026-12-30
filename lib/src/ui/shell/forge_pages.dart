import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart' show ReachedRepository;

import '../../app/fleet_model.dart';
import '../../app/forge_key_check.dart';
import '../../app/forge_projects.dart';
import '../../app/forge_records.dart';
import '../../app/machine_tools.dart';
import '../../app/machines.dart';
import '../../app/organization_source.dart';
import '../../app/project_forge.dart';
import '../../app/session.dart';
import '../../app/settings.dart';
import '../../app/vault.dart';
import '../forges_page.dart';
import '../page_explanation.dart';
import '../page_words.dart';
import '../project_forge_view.dart';
import 'explained.dart';
import 'forges_views.dart';

/// The vault of [machine], where an account of a forge is stored: whether the machine answers, and once a terminal a
/// token was typed in closed, its credentials read again through [toolsFor], unless [stillWatching] says its tools
/// were left.
ForgeTokenVault forgeTokenVaultOf(
  Machine machine, {
  required Machines machines,
  required OpenTerminal? open,
  required MachineTools Function(Machine machine) toolsFor,
  required bool Function(Machine machine, MachineTools tools) stillWatching,
}) {
  final fleet = machines.watching(machine);
  final answers = fleet?.reachability == Reachability.connected;
  return ForgeTokenVault(
    machine: machine,
    answers: answers,
    backend: answers ? fleet?.backend : null,
    open: open,
    afterStore: () async {
      final fleet = machines.watching(machine);
      final tools = toolsFor(machine);
      if (fleet == null || !stillWatching(machine, tools)) return;
      await tools.run(() => tools.vault.lookAt(fleet.backend, machine.name));
    },
  );
}

/// Every forge, as a page beside Machines and Projects, with the words about it.
Widget forgesPageOf({
  required Settings settings,
  required Machines machines,
  required Vault vault,
  required ForgeRecords records,
  required Organization? organization,
  required ForgeKeyCheck? keyCheck,
  required ForgeTokenVault Function(Machine machine) tokenVault,
  required Future<void> Function(Machine machine, {String? address}) connect,
  required void Function(OpenedForge forge) openForge,
}) => ExplainedPage(
  id: 'forges',
  title: 'Central forges',
  settings: settings,
  parts: const <({String title, String words})>[
    (
      title: 'What is in Central forges?',
      words:
          'Where your repositories are: the forges your machines\' projects name, and those the machine shown holds an '
          'account of. A machine reaches them with the account in its own vault; this window keeps no token.',
    ),
  ],
  page: ForgesPageView(
    machines: machines,
    vault: vault,
    records: records,
    organization: organization,
    keyCheck: keyCheck,
    tokenVault: tokenVault,
    connect: connect,
    openForge: openForge,
  ),
);

/// One forge's repositories, as a page, with the words about it. [addressOf] is a project's address as last read.
Widget forgePageOf({
  required Settings settings,
  required Machines machines,
  required OpenedForge forge,
  required ForgeRecords records,
  required Vault vault,
  required String Function(String project) addressOf,
  required ForgeTokenVault Function(Machine machine) tokenVault,
  required Future<void> Function(Machine machine, {String? address}) connect,
  required void Function() goBack,
  required void Function(ReachedRepository repository) openProject,
  required Future<void> Function({String? repository}) startInDefault,
  required Future<void> Function(FleetModel fleet, Machine machine, ReachedRepository repository) changesWaiting,
}) => PageExplanationScope(
  title: '',
  id: 'forge',
  settings: settings,
  parts: pageWords['forge']!,
  child: ForgePageView(
    machines: machines,
    forge: forge,
    records: records,
    vault: vault,
    usedOn: (repository) => machinesWorkingOn(machines, repository, addressOf: addressOf),
    tokenVault: tokenVault,
    connect: connect,
    goBack: goBack,
    openProject: openProject,
    startInDefault: startInDefault,
    changesWaiting: changesWaiting,
  ),
);

/// Opens the project that works on [repository], asking on which machine where several do.
Future<void> openProjectOfRepository(
  BuildContext context,
  ReachedRepository repository, {
  required Machines machines,
  required String Function(String project) addressOf,
  required void Function(Machine machine, String project, {bool onMachine}) openPageProject,
}) async {
  final matches = projectsOfRepository(machines, repository, addressOf: addressOf);
  if (matches.isEmpty) return;
  final chosen = matches.length == 1 ? matches.single : await askWhichMachineProject(context, matches);
  if (chosen != null && context.mounted) openPageProject(chosen.machine, chosen.project.name, onMachine: true);
}

/// Shows the changes waiting in [repository] at [machine], signed by the Porelo of this computer.
Future<void> showChangesWaitingIn(
  BuildContext context,
  ReachedRepository repository, {
  required Machines machines,
  required FleetModel fleet,
  required Machine machine,
}) => showWaitingChanges(context, waitingChangesOn(machines, machine, fleet, address: repository.https));
