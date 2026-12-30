import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:porelo_frontend/client.dart';

import '../../app/attention.dart';
import '../../app/block_tasks.dart';
import '../../app/fleet_model.dart';
import '../../app/machines.dart';
import '../../app/commands.dart';
import '../../app/desk.dart';
import '../../app/session.dart';
import '../../app/shell_model.dart';
import '../../app/task_starts.dart';
import '../attention_view.dart';
import '../image_settings_view.dart';
import '../page_explanation.dart';
import '../page_words.dart';
import '../refusal.dart';
import '../running_view.dart';
import '../shell_services.dart';
import '../task_view_acts.dart' show closeTaskView;
import '../start_row.dart';
import '../status_line.dart';
import '../work_page.dart';

/// Shows what a row's image was built with, read from its own machine.
void showImageSettingsOf(BuildContext context, Tile tile) {
  final task = tile.task;
  if (task == null) return;
  unawaited(showImageSettings(context, backend: tile.fleet.backend, task: task.name));
}

/// Every piece of work on every machine (or on [onlyMachine]), or what is open over it.
class WorkArea extends StatelessWidget {
  /// Constructor taking what the page reads and the actions its rows lead to.
  const WorkArea({
    required this.services,
    required this.attention,
    required this.workView,
    required this.listFocus,
    required this.blockTasks,
    required this.opened,
    required this.onLeaveSession,
    required this.machineSectionPath,
    required this.onNewWork,
    this.onChangeVm,
    required this.onAddMachine,
    required this.onOpenMachine,
    required this.tileActions,
    required this.onActOn,
    required this.onReadLog,
    required this.onSignIn,
    required this.onUnlock,
    this.onlyMachine,
    super.key,
  });

  /// What the page renders: the machines, the settings, the sessions, the logs.
  final ShellServices services;

  /// What waits on a person, which the rows follow.
  final Attention attention;

  /// How the page was left, kept by the window so it stays while something takes its place.
  final WorkView workView;

  /// What the list's focus is held by, so the keyboard can be given back to it.
  final FocusNode listFocus;

  /// The building blocks' tasks the rows show, where blocks are used.
  final BlockTasks? blockTasks;

  /// What is open over the frame on [Machine] (the selected one where null), or null when nothing is.
  final Widget? Function(Machine? on) opened;

  /// Leaves the session of a tab whose page is gone.
  final VoidCallback onLeaveSession;

  /// The way back from one of a machine's sections.
  final List<LeafPathStep> Function(Machine machine) machineSectionPath;

  /// Starts new work on a machine, where first when there is none given.
  final void Function(Machine? on) onNewWork;

  /// Opens a requested VM start or stop for this computer; absent where the frame offers none.
  final void Function(Machine machine, bool start)? onChangeVm;

  /// Asks which machine to watch next.
  final VoidCallback onAddMachine;

  /// Opens the page of a machine.
  final void Function(Machine machine) onOpenMachine;

  /// The actions of a row.
  final List<Command> Function(Tile tile) tileActions;

  /// Makes a row's work the one acted on.
  final void Function(Tile tile) onActOn;

  /// Opens a log of a row's work.
  final void Function(Tile tile) onReadLog;

  /// Signs an agent in on a machine, over the page; answers whether it is signed in then.
  final Future<bool> Function(Machine machine, String agent, String label) onSignIn;

  /// Unlocks a machine's vault.
  final Future<void> Function(Machine machine) onUnlock;

  /// The one machine whose work is listed, or null for every machine's.
  final Machine? onlyMachine;

  @override
  Widget build(BuildContext context) {
    final onlyMachine = this.onlyMachine;
    final candidates = services.machines.all
        .where((each) => !each.serverOnly && !services.machines.lacksPorelo(each))
        .toList();
    final target = onlyMachine ?? (candidates.length == 1 ? candidates.single : null);
    final changeVm = onChangeVm;
    final startVm = target == null || changeVm == null
        ? null
        : vmCommands(
            services.machines,
            target,
            run: (start) => changeVm(target, start),
          ).where((each) => each.id == 'machine.startVm').firstOrNull;
    // A refusal takes the place of the page, as on the machine's: a removal the machine refused,
    // said only in the status line, looked like nothing happening.
    final ownFleet = services.machines.watching(onlyMachine ?? services.machines.current);
    final opened = switch ((ownFleet, ownFleet?.refusal)) {
      (final fleet?, final refusal?) => RefusalView(refusal: refusal, fleet: fleet),
      _ => this.opened(onlyMachine),
    };
    // Only on a Mac, by Lima, and on Windows, by WSL, does this computer's page offer to set Porelo up on it.
    final bare = desk.isMac || desk.isWindows
        ? services.machines.all.where(services.machines.lacksPorelo).firstOrNull
        : null;
    // Nothing tells of a refusal but the drawing of it, and what took the page's place took the session's.
    if (opened != null) WidgetsBinding.instance.addPostFrameCallback((_) => onLeaveSession());
    final page =
        opened ??
        WorkPage(
          head: onlyMachine == null
              ? PageHead(title: 'Work', id: 'work', settings: services.settings)
              : PageHead(
                  title: MachineSection.tasks.label,
                  id: machineSectionPageId(MachineSection.tasks),
                  settings: services.settings,
                  path: machineSectionPath(onlyMachine),
                  pathKey: ValueKey('machine-section-path ${onlyMachine.name}'),
                ),
          explanation: onlyMachine == null
              ? PageExplanation(
                  id: 'work',
                  settings: services.settings,
                  parts: const <({String title, String words})>[
                    (
                      title: 'What is Work?',
                      words:
                          'All work on your machines: what is running, what has stopped, and the way to its terminal.',
                    ),
                  ],
                )
              : PageExplanation(
                  id: machineSectionPageId(MachineSection.tasks),
                  settings: services.settings,
                  parts: pageWords[machineSectionPageId(MachineSection.tasks)]!,
                ),
          view: workView,
          listFocus: listFocus,
          reveal: switch (services.machines.watching(services.machines.current)?.selectedTask) {
            final task? when services.shell.highlight != null => '${services.machines.current.name}/${task.name}',
            _ => null,
          },
          machines: services.machines,
          onlyMachine: onlyMachine,
          startVm: startVm,
          stoppedVm: onlyMachine == null ? services.machines.onlyStoppedVm : null,
          attention: attention,
          onNewWork:
              (startVm != null ||
                  (onlyMachine == null
                      ? services.machines.all.any(
                          (each) => services.machines.watching(each)?.reachability == Reachability.connected,
                        )
                      : services.machines.all.contains(onlyMachine) &&
                            services.machines.watching(onlyMachine)?.reachability == Reachability.connected))
              ? () => onNewWork(onlyMachine)
              : null,
          newWorkUnavailable: onlyMachine != null
              ? '${onlyMachine.name} is not answering.'
              : services.machines.all.every(services.machines.lacksPorelo)
              ? 'set up a machine first.'
              : 'no machine answers.',
          onAddAMachine: onAddMachine,
          onSetUpThisComputer: bare == null ? null : () => onOpenMachine(bare),
          running: (context) => RunningView(
            machines: services.machines,
            onlyMachine: onlyMachine,
            attention: attention,
            view: workView,
            sessions: services.sessions,
            logs: services.logs,
            focusNode: listFocus,
            onAnswer: () => services.shell.goTo(Section.attention),
            onReadLog: onReadLog,
            onImageSettings: (tile) => showImageSettingsOf(context, tile),
            viewOf: (tile) => tileActions(tile).where((each) => each.id == 'work.view').firstOrNull,
            onCloseView: (tile) => unawaited(closeTaskView(services.views, tile.fleet, tile.machine, tile.task!)),
            blockTasks: blockTasks,
          ),
          startsOn: (machine) => switch (services.machines.watching(machine)) {
            final fleet? => startRowsOn(
              machine,
              fleet,
              held: services.blocks?.heldStarts(machine.name) ?? const [],
              agents: attention.agentsFor?.call(machine) ?? const [],
            ),
            null => const [],
          },
          startsChanged: services.blocks?.heldChanged,
          startRow: (row) => StartRowView(
            row: row,
            namesMachine: onlyMachine == null,
            onStop: () {
              if (row.start case final start?) unawaited(row.fleet.stopStart(start));
            },
            onRepair: () => unawaited(switch (row.repair) {
              StartRepair.signIn => onSignIn(row.machine, row.agentName, row.agent),
              StartRepair.unlock => onUnlock(row.machine),
              null => Future<void>.value(),
            }),
          ),
          tile: (tile) => WorkTile(
            tile: tile,
            services: services,
            workView: workView,
            blockTasks: blockTasks,
            tileActions: tileActions,
            onActOn: onActOn,
            onReadLog: onReadLog,
            onSignIn: onSignIn,
            onUnlock: onUnlock,
            namesMachine: onlyMachine == null,
          ),
        );
    // What an action from a tile said, of the machine it acted on: the work page has tiles of every
    // machine, and an answer nobody saw was an action that seemed to do nothing.
    final machine = onlyMachine ?? services.machines.current;
    return Column(
      children: <Widget>[
        Expanded(child: page),
        if (!services.machines.lacksPorelo(machine))
          StatusLine(
            fleet: ownFleet,
            operations: services.operations,
            machine: machine.name,
            takingOff: services.machines.takingOff(machine),
            cannotNotify: services.notifications.problem,
            highlighted: false,
            onShowOperations: services.shell.openOperations,
          ),
      ],
    );
  }
}

/// One row of the list of work.
class WorkTile extends StatelessWidget {
  /// Constructor taking the row's tile and what its actions lead to.
  const WorkTile({
    required this.tile,
    required this.services,
    required this.workView,
    required this.blockTasks,
    required this.tileActions,
    required this.onActOn,
    required this.onReadLog,
    required this.onSignIn,
    required this.onUnlock,
    this.namesMachine = true,
    super.key,
  });

  /// Signs an agent in on a machine, by its name and what to call it.
  final Future<bool> Function(Machine machine, String agent, String label) onSignIn;

  /// Unlocks a machine's vault.
  final Future<void> Function(Machine machine) onUnlock;

  /// Whether the row names its machine.
  final bool namesMachine;

  /// The piece of work the row shows.
  final Tile tile;

  /// What the row renders: the machines, the place.
  final ShellServices services;

  /// How the work page was left, which the row's tabs are opened in.
  final WorkView workView;

  /// The building blocks' tasks the row shows, where blocks are used.
  final BlockTasks? blockTasks;

  /// The actions of a row.
  final List<Command> Function(Tile tile) tileActions;

  /// Makes a row's work the one acted on.
  final void Function(Tile tile) onActOn;

  /// Opens a log of a row's work.
  final void Function(Tile tile) onReadLog;

  @override
  Widget build(BuildContext context) {
    final task = tile.task;
    final selected =
        task != null && services.machines.current == tile.machine && tile.fleet.selectedTask?.name == task.name;
    final place = task == null ? null : WorkView.placeOf(tile.machine.name, task.name);
    final failed = task == null ? null : tile.fleet.failedStartOf(task);
    return WorkRow(
      tile: tile,
      actions: task == null ? const <Command>[] : tileActions(tile),
      terminalEnded: task != null && workView.terminalEnded(tile.machine.name, task),
      selected: selected,
      // Where the finder went to one of its commands, the selected work's menu shows it.
      highlight: selected ? services.shell.highlight : null,
      onShown: services.shell.shown,
      onSelect: task == null ? null : () => onActOn(tile),
      onFollow: place == null ? null : () => workView.showTab(place),
      onNewTerminal: task == null ? null : () => workView.showNewTerminal(tile.machine.name, task),
      onReadLog: task == null ? null : () => onReadLog(tile),
      onImageSettings: task == null ? null : () => showImageSettingsOf(context, tile),
      onCloseView: task == null ? null : () => unawaited(closeTaskView(services.views, tile.fleet, tile.machine, task)),
      onSeeInNeedsYou: () => services.shell.goTo(Section.attention),
      settings: services.machines.settings,
      blockTasks: blockTasks,
      namesMachine: namesMachine,
      startFailed: failed == null ? null : failedStartWords(failed, machine: tile.machine.name),
      startRepair: switch (failed == null ? null : failedStartRepair(failed)) {
        (final repair, final agent) => (
          repair.words,
          () => unawaited(switch (repair) {
            StartRepair.signIn => onSignIn(tile.machine, agent, ''),
            StartRepair.unlock => onUnlock(tile.machine),
          }),
        ),
        null => null,
      },
      onOpenTerminal:
          task == null ||
              task.mode == Mode.unattended ||
              tile.fleet.reachability != Reachability.connected ||
              Sessions.whyNot(task, tile.machine) != null
          ? null
          : () => _openTerminal(tile, task),
    );
  }

  /// Opens the work's terminal as its own command does. Work that just came up, or whose terminal ended, gets a new one:
  /// the session its start made may be over, and the person came to meet the agent.
  void _openTerminal(Tile tile, Task task) {
    if (tile.fleet.isReady(task) || workView.terminalEnded(tile.machine.name, task)) {
      return workView.showNewTerminal(tile.machine.name, task);
    }
    tileActions(tile).where((each) => each.id == 'work.session').firstOrNull?.run();
  }
}
