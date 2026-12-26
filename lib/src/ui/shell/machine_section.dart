import 'package:flutter/material.dart';

import '../../app/commands/command.dart';
import '../../app/fleet_model.dart';
import '../../app/machine_functions.dart';
import '../../app/machine_tools.dart';
import '../../app/machines.dart';
import '../../app/organization_source.dart';
import '../../app/shell_model.dart';
import '../../app/ssh_console.dart';
import '../filtered_list_section.dart';
import '../how_long.dart';
import '../page_explanation.dart';
import '../page_words.dart';
import '../shell_services.dart';
import '../ssh_console_view.dart';
import '../status_line.dart';
import '../tokens.dart';
import 'not_watched_yet_page.dart';
import 'put_project_here.dart';

/// A page of one section of a machine: its Tasks, Projects, Vault, tool pages, Machine Admins and Console, as the machine
/// answers or not.
///
/// What the frame owns - the work list, the opened views, the pages' menus and flows - comes in as builders and
/// callbacks, so the page holds nothing of the shell.
class MachineSectionPage extends StatelessWidget {
  /// The page of [section], of the machine the shell's place names.
  const MachineSectionPage({
    required this.section,
    required this.services,
    required this.toolsFor,
    required this.readAt,
    required this.filters,
    required this.organizationView,
    required this.organization,
    required this.putProjectHere,
    required this.pathOf,
    required this.opened,
    required this.facts,
    required this.tasks,
    required this.explainedLeaf,
    required this.vaultPage,
    required this.toolPage,
    required this.projectRows,
    required this.hasMachineAdmins,
    required this.onePage,
    required this.consoleLine,
    required this.onTryAgain,
    super.key,
  });

  /// The section drawn.
  final MachineSection section;

  /// What the frame renders and acts on.
  final ShellServices services;

  /// The tools of a machine.
  final MachineTools Function(Machine machine) toolsFor;

  /// When each place was read last, by its key.
  final Map<String, DateTime> readAt;

  /// The filter of each place, by its key, made where none is yet.
  final Map<String, TextEditingController> filters;

  /// The organization this computer reads, where it reads one; asked when the console is drawn.
  final OrganizationView? Function() organizationView;

  /// The organization itself, whose changes the Projects page follows; null where this computer reads none.
  final Organization? organization;

  /// What puts a project on a machine, or null where this person puts none on it.
  final Command? Function(Machine machine) putProjectHere;

  /// The way back from a section of a machine.
  final List<LeafPathStep> Function(Machine machine) pathOf;

  /// What is open over the frame, or null where nothing is.
  final Widget? Function({Machine? on}) opened;

  /// The machine's own page.
  final Widget Function() facts;

  /// The list of work of the one machine.
  final Widget Function(Machine machine) tasks;

  /// A leaf page with its explanation.
  final Widget Function(String explanationId, Widget leaf) explainedLeaf;

  /// The vault page of a machine.
  final Widget Function(Machine machine, FleetModel fleet, MachineTools tools, LeafHead head) vaultPage;

  /// A tool page of a machine.
  final Widget Function(Machine machine, FleetModel fleet, MachineSection section, MachineTools tools, LeafHead head)
  toolPage;

  /// The rows of the projects on a machine.
  final List<({String name, Widget row})> Function(Machine machine) projectRows;

  /// Whether a machine has Machine Admins.
  final bool Function(Machine machine) hasMachineAdmins;

  /// An organization's page of a host.
  final Widget Function(
    String host, {
    bool onlyAdmins,
    List<LeafPathStep>? path,
    String? explanationId,
    List<({String title, String words})>? explanation,
  })
  onePage;

  /// The SSH Console's line on a machine, as root where asked.
  final List<String> Function(Machine machine, {required bool asRoot}) consoleLine;

  /// Reads the section again after the machine was asked to answer.
  final Future<void> Function(Machine machine, MachineSection section, FleetModel fleet) onTryAgain;

  @override
  Widget build(BuildContext context) {
    final machine = services.shell.place.machine!;
    // A window that kept the place of a page a machine no longer has opens the machine itself.
    if (!services.machines.all.contains(machine) ||
        section == MachineSection.managing && !hasMachineAdmins(machine) ||
        services.machines.lacksPorelo(machine)) {
      return facts();
    }
    final fleet = services.machines.watching(machine);
    final explanationId = machineSectionPageId(section);
    if (fleet == null) {
      return NotWatchedYetPage(
        machine: machine,
        title: section.label,
        path: pathOf(machine),
        services: services,
        explanationId: explanationId,
      );
    }
    final tools = toolsFor(machine);
    return ListenableBuilder(
      listenable: Listenable.merge([
        fleet,
        tools.vault,
        tools.vault.devices,
        tools.connections,
        tools.inventory,
        tools.authentication,
        tools.readiness,
        tools.installation,
      ]),
      builder: (context, _) {
        // The page may go while it is open, as the machine says anew what it offers.
        if (!hasSection(fleet, section)) return facts();
        final answering = fleet.reachability == Reachability.connected;
        final readAgo = howLongSince(
          readAt[ShellPlace(Section.machine, machine: machine, machineSection: section).key],
        );
        final over = opened(on: machine);
        final notices = <Widget>[
          if (!answering) ...[
            Text(
              fleet.notNow?.stopped ?? false ? 'Stopped' : '${machine.name} does not answer.',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            if (fleet.notNow case final notNow?) Text(notNow.message),
            Text(readAgo == null ? 'The read time of these rows is not known.' : 'Read $readAgo ago; last known rows.'),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                key: const Key('machine-section-retry'),
                onPressed: () => onTryAgain(machine, section, fleet),
                child: const Text('Try again'),
              ),
            ),
          ],
        ];
        final placeKey = ShellPlace(Section.machine, machine: machine, machineSection: section).key;
        final LeafHead head = (
          id: 'machine-section $placeKey',
          path: pathOf(machine),
          pathKey: ValueKey('machine-section-path ${machine.name}'),
          notices: notices,
          stale: !answering,
          filter: filters.putIfAbsent(placeKey, TextEditingController.new),
        );
        // A section drawn as a leaf names itself; Tasks and Projects keep the head drawn here.
        final leaf = over == null && section != MachineSection.tasks && section != MachineSection.projects;
        final body =
            over ??
            switch (section) {
              MachineSection.tasks => tasks(machine),
              MachineSection.vault => explainedLeaf(explanationId, vaultPage(machine, fleet, tools, head)),
              MachineSection.projects => ListView(
                padding: const EdgeInsets.all(Space.normal),
                children: [
                  FilteredListSection(
                    key: ValueKey('machine-projects ${machine.name}'),
                    title: 'Projects',
                    storageId: 'machine-projects ${machine.name}',
                    rows: [for (final row in projectRows(machine)) (words: row.name, child: row.row)],
                  ),
                ],
              ),
              MachineSection.managing => onePage(
                machine.hostCard!.name,
                onlyAdmins: true,
                path: pathOf(machine),
                explanationId: machineAdminsPageId,
                explanation: machineAdminsWords,
              ),
              MachineSection.console => SshConsoleView(
                // Its own state per machine: a login chosen on one machine's console is never carried to the next.
                key: ValueKey<String>('ssh-console-view ${machine.name}'),
                machine: machine,
                head: head,
                settings: services.settings,
                commandFor: ({required asRoot}) => consoleLine(machine, asRoot: asRoot),
                openTerminal: services.sessions.openTerminal,
                // In the words the page and the console's own refusal use, and nothing is started.
                unavailable: sshConsoleRefusal(machine) ?? (answering ? null : '${machine.name} does not answer.'),
                rootOffered: rootConsoleOffered(machine, organizationView()),
                rootUnavailable:
                    sshConsoleRefusal(machine, asRoot: true) ?? (answering ? null : '${machine.name} does not answer.'),
              ),
              _ => explainedLeaf(explanationId, toolPage(machine, fleet, section, tools, head)),
            };
        // An answering machine's Tasks list draws this head itself, with its count and filter.
        final ownHead =
            !leaf && (section != MachineSection.tasks || over != null || fleet.refusal != null || !answering);
        // The head drawn here is the page's where nothing is opened over it and nothing below draws one: Projects,
        // or Tasks while a refusal takes its list's place.
        final explained =
            over == null &&
            (section == MachineSection.projects || section == MachineSection.tasks && fleet.refusal != null);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (ownHead)
              Padding(
                padding: const EdgeInsets.all(Space.normal),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PageHead(
                      title: section.label,
                      path: pathOf(machine),
                      pathKey: ValueKey('machine-section-path ${machine.name}'),
                      id: explained ? explanationId : null,
                      settings: explained ? services.settings : null,
                    ),
                    if (explained)
                      PageExplanation(id: explanationId, settings: services.settings, parts: pageWords[explanationId]!),
                    ...notices,
                    // In the head, as a machine that does not answer has its rows below shut, and this needs no answer.
                    if (over == null && section == MachineSection.projects)
                      PutProjectHereButton(
                        command: () => putProjectHere(machine),
                        organization: organization,
                        highlight: services.shell.highlight,
                      ),
                  ],
                ),
              ),
            Expanded(
              child: over != null || answering || leaf
                  ? body
                  : ExcludeFocus(
                      child: IgnorePointer(
                        child: Opacity(opacity: Opacities.stale, child: body),
                      ),
                    ),
            ),
            if (over != null || section != MachineSection.tasks && section != MachineSection.managing)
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
      },
    );
  }
}
