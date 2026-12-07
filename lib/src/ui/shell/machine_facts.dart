import 'package:flutter/material.dart';

import '../../app/commands.dart';
import '../../app/fleet_model.dart';
import '../../app/host_runs.dart';
import '../../app/machine_tools.dart';
import '../../app/machines.dart';
import '../../app/shell_model.dart';
import '../../app/vault.dart';
import '../facts_page.dart';
import '../host_held_notice.dart';
import '../filtered_list_section.dart';
import '../page_explanation.dart';
import '../page_words.dart';
import '../refusal.dart';
import '../shell_services.dart';
import '../status_line.dart';

import 'package:porelo_frontend/client.dart';

import '../machine_switcher.dart';
import '../machines_page.dart';

/// A machine's facts page: its state, its vault, its work and its actions, or its managing page where [managing],
/// or the page of its preparation while one runs.
class MachineFacts extends StatelessWidget {
  /// The page of the machine [pageMachine] resolves from the one the shell names.
  const MachineFacts({
    required this.services,
    required this.hostRuns,
    required this.pageMachine,
    required this.openedOver,
    required this.preparationCommands,
    required this.toolsFor,
    required this.keepTheVaultButtonTrue,
    required this.managingPage,
    required this.onOrganizationsPage,
    required this.menuOf,
    required this.panicOf,
    required this.vaultButtons,
    required this.onePage,
    required this.onMyMachines,
    this.managing = false,
    this.head,
    super.key,
  });

  /// What the frame renders and acts on.
  final ShellServices services;

  /// The preparations of hosts running here.
  final HostRuns hostRuns;

  /// Whether the page is the machine's managing page, drawn under [head].
  final bool managing;

  /// The head of a section page, drawn in place of the page's own.
  final LeafHead? head;

  /// The machine the page is about, resolved from the one the shell names.
  final Machine Function(Machine named) pageMachine;

  /// What is open over the frame on a machine, or null where nothing is.
  final Widget? Function({Machine? on}) openedOver;

  /// The commands of a preparation.
  final List<Command> Function(HostPreparation preparation) preparationCommands;

  /// The tools of a machine.
  final MachineTools Function(Machine machine) toolsFor;

  /// Keeps the vault's button true to the machine's vault.
  final void Function(Machine machine, FleetModel fleet) keepTheVaultButtonTrue;

  /// The machine's managing page.
  final Widget Function(Machine machine, FleetModel fleet, MachineTools tools, VaultState? vault, LeafHead head)
  managingPage;

  /// Whether the machine's page is its organization's page of it.
  final bool Function(Machine machine) onOrganizationsPage;

  /// The machine's menu.
  final List<Command> Function(Machine machine) menuOf;

  /// The command that stops everything on the machine.
  final Command Function(Machine machine) panicOf;

  /// The vault's buttons of a machine.
  final Widget Function(Machine machine, FleetModel fleet, Vault vault) vaultButtons;

  /// An organization's page of a host, with `work` in it.
  final Widget Function(String host, {Widget? work, String? explanationId}) onePage;

  /// Goes to *My machines*.
  final VoidCallback onMyMachines;

  @override
  Widget build(BuildContext context) {
    final head = this.head;
    final machine = pageMachine(services.shell.itemMachine ?? services.machines.current);
    final preparation = hostRuns.preparing.where((run) => run.name == machine.name).firstOrNull;
    if (preparation != null) {
      final over = openedOver(on: machine);
      if (over != null) return over;
      return FactsPage(
        title: preparation.name,
        settings: services.settings,
        explanationId: 'machine',
        explanation: pageWords['machine']!,
        highlight: services.shell.highlight,
        facts: [
          (label: 'State', value: hostPreparationWords(preparation), known: true),
          (
            label: 'Setup',
            value: preparation.problem ?? preparation.session.fix ?? preparation.session.stepText,
            known: true,
          ),
        ],
        commands: preparationCommands(preparation),
      );
    }
    final watched = services.machines.all.contains(machine);
    final fleet = watched ? services.machines.watching(machine) : null;
    final tools = watched ? toolsFor(machine) : null;
    final ownVault = tools?.vault;
    Widget withStatus(Widget page) => !watched
        ? page
        : Column(
            children: [
              Expanded(child: page),
              StatusLine(
                fleet: fleet,
                operations: services.operations,
                machine: machine.name,
                cannotNotify: services.notifications.problem,
                highlighted: services.shell.highlight == 'operations.show',
                onShowOperations: services.shell.openOperations,
              ),
            ],
          );
    if (fleet case final ownFleet?) {
      keepTheVaultButtonTrue(machine, ownFleet);
      if (ownFleet.refusal case final refusal?) return withStatus(RefusalView(refusal: refusal, fleet: ownFleet));
      final over = openedOver(on: machine);
      if (over != null) return withStatus(over);
    }
    final vault = ownVault?.about == machine.name ? ownVault?.state : null;
    final read = fleet?.listRead ?? false;
    if (managing && head != null && fleet != null && !onOrganizationsPage(machine)) {
      return withStatus(managingPage(machine, fleet, tools!, vault, head));
    }
    final onOrg = onOrganizationsPage(machine);
    // The page's one head draws its explanation: the managing head where there is one, else the organization's page
    // of the machine where it is drawn in that, else this page's own.
    final explanationId = head != null
        ? machineSectionPageId(MachineSection.managing)
        : onOrg
        ? null
        : 'machine';
    final page = FactsPage(
      embedded: onOrg,
      title: machine.name,
      settings: explanationId == null ? null : services.settings,
      explanationId: explanationId,
      explanation: explanationId == null ? const [] : pageWords[explanationId]!,
      head: head == null
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PageHead(
                  title: MachineSection.managing.label,
                  id: explanationId,
                  settings: services.settings,
                  path: head.path,
                  pathKey: head.pathKey,
                  subtitle:
                      '${_reachWords(machine, fleet)}'
                      ' · Porelo ${fleet?.info?.version ?? 'not read'}',
                ),
                ...head.notices,
              ],
            ),
      // A machine with an organization's card is named, with its state and version, in its page's one head.
      identity: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!onOrg)
            Text('${machine.where}${machineKind(services.machines, machine)}', key: const Key('machine-kind')),
          // What the host says of the work it holds back: the same message the Needs you row draws.
          if (fleet != null) HostHeldNotice(fleet: fleet, host: machine.name, saysNotKnown: true),
        ],
      ),
      highlight: services.shell.highlight,
      path: [(label: 'My machines', go: onMyMachines)],
      busy: (fleet?.busy ?? false) || (ownVault?.busy ?? false),
      facts: [
        if (!onOrg) ...[
          (label: 'Last read', value: 'not read — the connection does not report a read time', known: false),
          (
            label: 'Porelo',
            value: fleet?.info?.version ?? 'not read — Porelo has not answered',
            known: fleet?.info != null,
          ),
          (label: 'State', value: _reachWords(machine, fleet), known: true),
        ],
        (
          label: 'Vault',
          value: vault == null
              ? 'not read — this machine has not answered about its vault'
              : !vault.exists
              ? 'No vault yet'
              : vault.readable
              ? 'Open · ${vault.credentials.length} entries'
              : 'Shut · entry count not read',
          known: vault != null,
        ),
        (label: 'Tasks', value: read ? '${fleet?.tasks.length}' : 'not read — Porelo has not answered', known: read),
        (
          label: 'Projects',
          value: read
              ? '${projectsOnMachine(services.machines, machine).length}'
              : 'not read — Porelo has not answered',
          known: read,
        ),
        (
          label: 'Health',
          value: tools?.readiness.health != null
              ? tools!.readiness.verdict
              : 'not read — run Check whether this machine can run anything',
          known: tools?.readiness.health != null,
        ),
        (
          label: 'Address',
          value: machine.where.isEmpty ? (machine.whyNotReachableHere ?? 'not stored in frontend.json') : machine.where,
          known: machine.where.isNotEmpty,
        ),
      ],
      commands: watched
          ? [
              for (final command in [...menuOf(machine), panicOf(machine)])
                if ({
                      'fleet.refresh',
                      'vault.shut',
                      'vault.passphrase',
                      'vault.make',
                      'machine.doctor',
                      'machine.panic',
                      'machine.stop',
                      'machine.clear',
                    }.contains(command.id) ||
                    command.id.contains('takeDown'))
                  if (command.id != 'vault.shut' || vault?.readable == true)
                    if (command.id != 'vault.passphrase' || vault?.readable != true)
                      command.unless(
                        command.id.startsWith('vault.') && vault == null
                            ? 'This machine has not answered about its vault.'
                            : null,
                      ),
            ]
          : [],
      primary: managing
          ? 'machine.stop'
          : vault?.readable == false
          ? 'vault.passphrase'
          : 'fleet.refresh',
      menuCommands: watched
          ? menuOf(machine)
                .where(
                  (command) =>
                      !{
                        'fleet.refresh',
                        'vault.shut',
                        'vault.passphrase',
                        'vault.make',
                        'machine.doctor',
                        'machine.stop',
                        'machine.clear',
                      }.contains(command.id) &&
                      !command.id.contains('takeDown'),
                )
                .map(
                  (command) => command.unless(
                    command.id.startsWith('vault.') && command.id != 'vault.show' && vault == null
                        ? 'This machine has not answered about its vault.'
                        : null,
                  ),
                )
                .toList()
          : [],
      tools: fleet != null && ownVault != null && vault != null ? vaultButtons(machine, fleet, ownVault) : null,
    );
    return withStatus(
      onOrg ? onePage(machine.hostCard!.name, work: page, explanationId: head == null ? 'machine' : null) : page,
    );
  }
}

/// What a machine's page says of its reach. A server prepared with no project has no daemon by design, which is
/// not a fault, so it is never said to be not answering.
String _reachWords(Machine machine, FleetModel? fleet) => machine.serverOnly
    ? noProjectYet
    : fleet?.reachability == Reachability.connected
    ? 'Connected'
    : 'Not answering';
