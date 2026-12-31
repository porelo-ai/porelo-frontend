import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_block/porelo_block.dart' show BlockTask;
import 'package:porelo_frontend/client.dart' show taskNameShown;

import '../../app/console_panel.dart';
import '../../app/machines.dart';
import '../../app/session.dart';
import '../tokens.dart';
import 'console_panel_view.dart';

/// What the shell does with the side panel that shows one task's console: opens it for a block, closes it, moves the
/// keyboard between it and the page beside it, and lets it go once the session is taken elsewhere.
class ConsolePanelActs {
  /// Takes the window's sessions and machines, and how the shell says something on every page and opens a task's page.
  ConsolePanelActs({
    required this.sessions,
    required this.machines,
    required this.sayEverywhere,
    required this.openTaskPage,
  }) {
    sessions.addListener(_sessionsMoved);
  }

  /// The window's one session.
  final Sessions sessions;

  /// The machines watched.
  final Machines machines;

  /// Says words where every page shows them.
  final void Function(String words) sayEverywhere;

  /// Opens a task's page on its machine.
  final void Function(Machine machine, BlockTask task) openTaskPage;

  /// Which task, whose agent and how wide.
  final ConsolePanel panel = ConsolePanel(narrowest: Sizes.consolePanelNarrowest, widest: Sizes.consolePanelWidest);

  /// The keyboard of the panel's terminal.
  final terminalFocus = FocusNode(debugLabel: 'console panel');

  /// The keyboard of the page beside the panel, where nothing on it held it before.
  final pageFocus = FocusNode(debugLabel: 'page beside the console', skipTraversal: true);

  // What held the keyboard on the page when F6 last moved it to the panel.
  FocusNode? _onThePage;

  /// The session the panel shows, or null.
  Session? get session => sessions.home == SessionHome.panel ? sessions.current : null;

  /// Shows [task]'s console, its [agent]'s terminal, in the panel; [machine] is null where the window no longer lists
  /// it. Where it cannot open, says why on every page and opens nothing.
  void show(Machine? machine, BlockTask task, String agent) {
    final watched = machine == null ? null : machines.watching(machine);
    String notOpened(String why) =>
        'The console of ${watched?.shownOf(task.name) ?? taskNameShown([task.name])} was not opened: $why';
    if (machine == null) return sayEverywhere(notOpened('this window no longer lists ${task.machine}.'));
    final fleet = watched;
    if (fleet == null) return sayEverywhere(notOpened('${machine.name} is not answering yet.'));
    final listed = fleet.tasks.where((each) => each.project == task.project && each.name == task.name).firstOrNull;
    if (listed == null) return sayEverywhere(notOpened('${machine.name} does not list it.'));
    if (Sessions.whyNot(listed, machine) case final why?) return sayEverywhere(notOpened(why.words));
    if (panel.shows(task) && session != null) return _toTheTerminal();
    final before = sessions.current;
    final returnTo = panel.isOpen ? null : FocusManager.instance.primaryFocus;
    sessions.openOn(
      listed.name,
      machine,
      called: () => fleet.shownOf(listed.name),
      startedAt: listed.running ? listed.startedAt : null,
      home: SessionHome.panel,
    );
    fleet.terminalOpened(listed);
    if (before != null && !identical(before, sessions.current)) {
      machines.watching(before.machine)?.say('Left the session in ${before.shown}; the work there carries on.');
    }
    panel.open(machine, task, agent, returnTo: returnTo);
    _toTheTerminal();
  }

  /// Closes the panel while it shows [task]; otherwise does nothing.
  void closeFor(BlockTask task) {
    if (panel.shows(task)) close();
  }

  /// Closes the panel and leaves its session, the work there carrying on; the keyboard goes back to where it was
  /// before the panel opened, or to the page where that is gone.
  void close() {
    final back = panel.close();
    _onThePage = null;
    if (sessions.home == SessionHome.panel && sessions.any) sessions.leave().ignore();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // The window may have closed meanwhile, its focus nodes let go.
      if (!_disposed) _focusThere(back);
    });
  }

  /// *Open on the Task page*: the task's page in the window, the panel staying open.
  void openOnTheTaskPage() {
    final machine = panel.machine;
    final task = panel.task;
    if (machine != null && task != null) openTaskPage(machine, task);
  }

  /// F6 on the page: the keyboard to the panel's terminal, while the panel is open.
  KeyEventResult fromThePage(KeyEvent event) {
    if (!panel.isOpen || !isPanelSwitch(event)) return KeyEventResult.ignored;
    if (event is KeyDownEvent) {
      _onThePage = FocusManager.instance.primaryFocus;
      _toTheTerminal();
    }
    return KeyEventResult.handled;
  }

  /// F6 in the panel: the keyboard back to where it was on the page, or where it was when the panel opened, or to
  /// the page.
  void toThePage() {
    final before = panel.returnTo;
    // Where the keyboard was when the panel opened counts only while it lies on the page beside it.
    final onThePage = before != null && pageFocus.descendants.contains(before) ? before : null;
    _focusThere(_onThePage ?? onThePage);
  }

  void _toTheTerminal() {
    if (terminalFocus.context != null) return terminalFocus.requestFocus();
    // The terminal is drawn in the next frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_disposed && panel.isOpen && terminalFocus.context != null) terminalFocus.requestFocus();
    });
  }

  void _focusThere(FocusNode? there) {
    final mounted = there != null && (there.context?.mounted ?? false) && there.canRequestFocus;
    if (mounted) return there.requestFocus();
    if (pageFocus.context != null) pageFocus.requestFocus();
  }

  /// The session taken under *Running*, or left by anything else: the panel has nothing left to show.
  void _sessionsMoved() {
    if (panel.isOpen && session == null) {
      panel.close();
      _onThePage = null;
    }
  }

  /// Whether [dispose] ran: a callback after it touches nothing.
  var _disposed = false;

  /// Lets go of what it holds.
  void dispose() {
    _disposed = true;
    sessions.removeListener(_sessionsMoved);
    panel.dispose();
    terminalFocus.dispose();
    pageFocus.dispose();
  }
}
