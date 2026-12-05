import 'package:flutter/material.dart';
import 'package:porelo_frontend/client.dart';

import '../../app/commands.dart';
import '../../app/fleet_model.dart';
import '../../app/machine_tools.dart';
import '../../app/machines.dart';
import '../../app/shell_model.dart';
import '../expandable_list_row.dart' show StateChip;
import '../filtered_list_section.dart';
import '../how_long.dart';
import '../managing_page.dart';
import '../page_explanation.dart';
import '../page_words.dart';
import '../shell_services.dart';

/// A machine's managing page: its head once, its facts as four tiles, its actions with the
/// reason a waiting one waits beside it, and what cannot be undone apart.
class MachineManaging extends StatelessWidget {
  /// Constructor taking the machine, what was read of it, and the commands the page offers.
  const MachineManaging({
    required this.machine,
    required this.fleet,
    required this.tools,
    required this.vault,
    required this.head,
    required this.services,
    required this.menu,
    required this.panic,
    required this.sectionReadAt,
    super.key,
  });

  /// The machine the page is about.
  final Machine machine;

  /// What is on the machine.
  final FleetModel fleet;

  /// What was read of the machine's vault, connections and readiness.
  final MachineTools tools;

  /// What the machine said of its vault, or null where it has not answered.
  final VaultState? vault;

  /// The path line and notices of the page.
  final LeafHead head;

  /// What the page renders: the machines, the settings, the highlight.
  final ShellServices services;

  /// The machine's menu.
  final List<Command> menu;

  /// The command that stops everything on the machine.
  final Command panic;

  /// When each place was last read, by the place's key.
  final Map<String, DateTime?> sectionReadAt;

  @override
  Widget build(BuildContext context) {
    final vault = this.vault;
    final answering = fleet.reachability == Reachability.connected;
    final all = [...menu, panic];
    Command noVault(Command command) => command.unless(
      command.id.startsWith('vault.') && command.id != 'vault.show' && vault == null
          ? 'This machine has not answered about its vault.'
          : null,
    );
    Command? byId(String id) => all.where((command) => command.id == id).map(noVault).firstOrNull;
    final actionIds = [
      'machine.doctor',
      'fleet.refresh',
      if (vault?.readable == true) 'vault.shut',
      if (vault != null && vault.exists && !vault.readable) 'vault.open',
      if (vault?.readable != true) 'vault.passphrase',
      // Made already is done: only a machine without one, or not read, is offered it.
      if (vault == null || !vault.exists) 'vault.make',
      'machine.stop',
    ];
    const dangerIds = {'machine.panic', 'machine.clear'};
    final placed = {...actionIds, ...dangerIds, 'vault.make', 'vault.shut', 'vault.passphrase', 'vault.open'};
    final readiness = tools.readiness;
    final health = readiness.health;
    final missing = readiness.probes.where((probe) => probe.stopsIt).map((probe) => probe.name).toList();
    final notFine = readiness.worthReading.map((probe) => probe.name).toList();
    final read = fleet.listRead;
    final readAt = howLongSince(
      sectionReadAt[ShellPlace(Section.machine, machine: machine, machineSection: MachineSection.managing).key],
    );
    final kind = machine.kind == 'wsl'
        ? machine.where
        : machine.needsATunnel
        ? 'Over ssh'
        : 'This computer';
    return ManagingPage(
      busy: fleet.busy || tools.vault.busy,
      highlight: services.shell.highlight,
      head: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHead(
            title: machine.name,
            id: machineSectionPageId(MachineSection.managing),
            settings: services.settings,
            titleInAppBar: false,
            pathTitle: MachineSection.managing.label,
            path: head.path,
            pathKey: head.pathKey,
            titleChip: StateChip(answering ? 'Connected' : 'Not answering'),
            subtitle: '$kind · Porelo ${fleet.info?.version ?? 'not read'}',
          ),
          PageExplanation(
            id: machineSectionPageId(MachineSection.managing),
            settings: services.settings,
            parts: pageWords[machineSectionPageId(MachineSection.managing)]!,
          ),
          ...head.notices,
        ],
      ),
      facts: [
        (
          id: 'connection',
          label: 'Connection',
          icon: Icons.lan_outlined,
          value: answering ? 'Connected' : 'Not answering',
          detail: machine.where,
          known: true,
          code: true,
        ),
        (
          id: 'vault',
          label: 'Vault',
          icon: Icons.key_outlined,
          value: vault == null
              ? 'not read'
              : !vault.exists
              ? 'None'
              : vault.readable
              ? 'Open'
              : 'Shut',
          detail: vault == null
              ? 'this machine has not answered about its vault'
              : !vault.exists
              ? 'No vault yet'
              : vault.readable
              ? counted(vault.credentials.length, 'entry', 'entries')
              : 'entry count not read',
          known: vault != null,
          code: false,
        ),
        (
          id: 'work',
          label: 'Work',
          icon: Icons.work_outline,
          value: read
              ? counted(fleet.tasks.where((task) => task.runningWork).length, 'task running', 'tasks running')
              : 'not read',
          detail: read
              ? counted(projectsOnMachine(services.machines, machine).length, 'project', 'projects')
              : 'Porelo has not answered',
          known: read,
          code: false,
        ),
        (
          id: 'health',
          label: 'Health',
          icon: Icons.health_and_safety_outlined,
          value: health == null
              ? 'not read'
              : health.ready
              ? 'Can run work'
              : 'Cannot run work',
          detail: health == null
              ? 'run Check whether this machine can run anything'
              : missing.isNotEmpty
              ? 'Missing: ${missing.join(', ')}'
              : notFine.isNotEmpty
              ? 'Not fine: ${notFine.join(', ')}'
              : 'Nothing is missing',
          known: health != null,
          code: false,
        ),
      ],
      primary: 'machine.doctor',
      actions: [for (final id in actionIds) ?byId(id)],
      danger: [
        if (byId('machine.panic') case final panic?)
          (
            command: panic,
            title: 'Stop everything on this machine',
            words: 'Stops every task at once. Their work stays.',
            button: 'Stop everything',
          ),
        if (byId('machine.clear') case final clear?)
          (
            command: clear,
            title: 'Clear this machine of everything Porelo put there',
            words: 'Removes tasks, images and settings. Asks again before it starts.',
            button: 'Clear this machine…',
          ),
      ],
      menuTooltip: 'What ${machine.name} can be told to do',
      menuCommands: [
        for (final command in menu)
          if (!placed.contains(command.id)) noVault(command),
      ],
      lastRead: readAt == null ? 'Last read: the connection does not report a read time.' : 'Last read: $readAt ago.',
    );
  }
}
