import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xterm/xterm.dart';

import '../app/desk.dart';
import '../app/earlier_output.dart';
import '../app/fleet_backend.dart';
import '../app/session.dart';
import '../app/tmux_history.dart';
import '../app/vault_devices.dart' show clockTime;

import 'package:guided_walk/guided_walk.dart';

import 'tokens.dart';
import 'terminal_copy.dart';
import 'session_terminal.dart';
import 'terminal_links.dart';
import 'terminal_look.dart';
import 'earlier_output_pane.dart';

/// A shell inside running work, drawn in the window.
///
/// **The window is not the session.** What is at the far end is a multiplexer inside the
/// container, so closing this leaves it running and opening it again finds it as it was. Two of
/// the sentences on this screen exist only to say that, because an interface that people think
/// ends their work when they leave it is one they do not leave.
///
/// **It has one place**, a tab of *Running*, which says whose it is and how to go elsewhere; going
/// elsewhere is leaving it.
class SessionView extends StatefulWidget {
  /// Constructor taking the session, and what opens another where this way in failed.
  const SessionView({
    required this.session,
    required this.focusNode,
    this.backend,
    this.nextStep,
    this.onKey,
    this.ground,
    super.key,
  });

  /// The daemon of the machine this session's task runs on, which holds its earlier output; null where none is
  /// offered, and then no *Earlier output* is.
  final FleetBackend? backend;

  /// Sees a key before the far end does; what it handles never gets there.
  final FocusOnKeyEventCallback? onKey;

  /// The console's ground where it is not the window's own dark, as in the side panel; null for the usual one.
  final Color? ground;

  /// The session being typed into.
  final Session session;

  /// The frame's keyboard for what is open — **handed to the terminal itself**.
  ///
  /// Every other thing that opens over the frame is read rather than typed into, so the frame
  /// holding the keyboard costs them nothing. A terminal is the opposite: with the frame holding
  /// it, `Escape` closed this pane and never reached the far end, which would have made `vim`
  /// unusable inside a session and was found by asking where the key went rather than by
  /// assuming.
  final FocusNode focusNode;

  /// What can be done where this way in failed, said under its problem.
  final Widget? nextStep;

  @override
  State<SessionView> createState() => _SessionViewState();
}

class _SessionViewState extends State<SessionView> {
  /// What is selected, so a copy can be made of it as it shows. A plain drag is the program's whole
  /// where it asked for a drag's motion, so tmux selects past the screen's edge.
  final _selection = TerminalController(pointerInputs: const PointerInputs({PointerInput.tap, PointerInput.drag}));

  /// Where the screen stands in what the session wrote: the wheel goes back into it, and new output leaves the view
  /// where the person reads until they come back to the end.
  final _scroll = ScrollController();

  /// Where the earlier output pane stands: 0 at its newest line, more the older.
  final _earlierScroll = ScrollController();

  /// Whether the person has scrolled back from the latest line, and *Jump to latest* shows.
  bool _back = false;

  /// What is selected in the earlier output pane, or null: the pane cannot hold the keyboard, so a copy key is
  /// answered here, and goes to the terminal only where nothing is selected there.
  String? _paneSelection;

  /// The session's earlier output, fetched once the person asks for it; null until then and where no backend is given.
  EarlierOutput? _earlier;

  Session get session => widget.session;

  /// Whether the terminal held the keyboard when last told: a report goes out only on a change.
  late bool _focused;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_moved);
    _selection.addListener(_terminalSelected);
    _focused = widget.focusNode.hasFocus;
    widget.focusNode.addListener(_focusChanged);
  }

  /// The far end hears when the terminal gains and loses the keyboard, where it asked to.
  void _focusChanged() {
    final now = widget.focusNode.hasFocus;
    if (now == _focused) return;
    _focused = now;
    session.focused(gained: now);
  }

  /// Only a move changes it: lines written below move nothing, so they neither pull the view down nor turn it back.
  /// The end is the terminal's own: it follows only exactly there, so anywhere short of it the button shows.
  void _moved() {
    final at = _scroll.position;
    final back = at.pixels < at.maxScrollExtent;
    if (back != _back) setState(() => _back = back);
  }

  /// Ctrl+C and Ctrl+Shift+C copy the pane's selection where it has one; the key then never reaches the program in
  /// the session, which Ctrl+C would interrupt. Anywhere else the key goes on as before.
  KeyEventResult _key(FocusNode node, KeyEvent event) {
    final selected = _paneSelection;
    final copy =
        selected != null &&
        selected.isNotEmpty &&
        _earlier != null &&
        event.logicalKey == LogicalKeyboardKey.keyC &&
        HardwareKeyboard.instance.isControlPressed &&
        !HardwareKeyboard.instance.isAltPressed;
    if (copy) {
      if (event is KeyDownEvent) unawaited(copyToClipboard(selected));
      return KeyEventResult.handled;
    }
    final passed = widget.onKey?.call(node, event) ?? KeyEventResult.ignored;
    return passed == KeyEventResult.ignored && _paged(event) ? KeyEventResult.handled : passed;
  }

  /// Whether a page key, with Shift or without, goes on past the oldest line the task's tmux holds: up into the earlier
  /// output, and there back down until its newest line, from where the keys are the terminal's again.
  bool _paged(KeyEvent event) {
    final up = event.logicalKey == LogicalKeyboardKey.pageUp;
    if (event is KeyUpEvent || !up && event.logicalKey != LogicalKeyboardKey.pageDown) return false;
    final keys = HardwareKeyboard.instance;
    if (keys.isControlPressed || keys.isAltPressed || keys.isMetaPressed) return false;
    final atOldest = TmuxHistory.of(session.terminal)?.atOldest ?? false;
    if (_earlier == null) {
      if (!up || !atOldest || widget.backend == null) return false;
      _openEarlier();
      return true;
    }
    if (!_earlierScroll.hasClients) return false;
    final pane = _earlierScroll.position;
    if (pane.pixels <= pane.minScrollExtent && !(up && atOldest)) return false;
    _turnEarlier((up ? 1 : -1) * pane.viewportDimension * 0.9);
    return true;
  }

  /// Moves the earlier output by [older] pixels towards its oldest line.
  void _turnEarlier(double older) {
    if (!_earlierScroll.hasClients) return;
    final pane = _earlierScroll.position;
    pane.jumpTo((pane.pixels + older).clamp(pane.minScrollExtent, pane.maxScrollExtent));
  }

  /// The wheel turned up past the oldest line there is goes on into the earlier output.
  void _wheeledUp(double by) {
    final terminal = session.terminal;
    final ofTmux = TmuxHistory.of(terminal);
    final atOldest = ofTmux != null
        ? ofTmux.atOldest
        : !terminal.isUsingAltBuffer &&
              !terminal.mouseMode.reportScroll &&
              (!_scroll.hasClients || _scroll.position.pixels <= _scroll.position.minScrollExtent);
    if (!atOldest) return;
    if (_earlier == null) {
      _openEarlier();
    } else {
      _turnEarlier(by);
    }
  }

  /// A selection made in the terminal replaces the pane's: a copy key copies the one made last.
  void _terminalSelected() {
    if (_selection.selection != null) _paneSelection = null;
  }

  /// Opens the pane of earlier output above the terminal, which starts fetching when it is shown.
  void _openEarlier() {
    final backend = widget.backend;
    if (backend == null || _earlier != null) return;
    setState(
      () => _earlier = EarlierOutput(
        backend: backend,
        task: session.task,
        // What the person went back through in tmux is held too, and not shown a second time above it.
        heldLines: math.min(
          Session.scrollback,
          session.terminal.buffer.lines.length + (TmuxHistory.of(session.terminal)?.back ?? 0),
        ),
      ),
    );
  }

  void _closeEarlier() {
    final earlier = _earlier;
    if (earlier == null) return;
    setState(() {
      _earlier = null;
      _paneSelection = null;
    });
    earlier.dispose();
    widget.focusNode.requestFocus();
  }

  /// Goes to the latest line, and gives the keyboard back to the terminal the button took it from.
  void _toTheLatest() {
    if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
    widget.focusNode.requestFocus();
  }

  /// Another session shown in this one's place starts with nothing selected, and where the keyboard stays, the session
  /// left hears it lost it and the one shown that it gained it; another focus node is listened to.
  @override
  void didUpdateWidget(SessionView old) {
    super.didUpdateWidget(old);
    final was = _focused;
    if (old.focusNode != widget.focusNode) {
      old.focusNode.removeListener(_focusChanged);
      widget.focusNode.addListener(_focusChanged);
      _focused = widget.focusNode.hasFocus;
    }
    if (old.session != widget.session) {
      _selection.clearSelection();
      _paneSelection = null;
      final earlier = _earlier;
      _earlier = null;
      earlier?.dispose();
      if (was) old.session.focused(gained: false);
      if (_focused) session.focused(gained: true);
    }
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_focusChanged);
    _earlier?.dispose();
    _selection
      ..removeListener(_terminalSelected)
      ..dispose();
    _scroll
      ..removeListener(_moved)
      ..dispose();
    _earlierScroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: session,
    builder: (context, _) {
      final over = session.state == SessionState.over;
      final scheme = Theme.of(context).colorScheme;

      return Column(
        children: <Widget>[
          if (session.problem != null)
            Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                border: Border.all(color: scheme.outlineVariant, width: Sizes.divider),
              ),
              padding: const EdgeInsets.all(Space.normal),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(session.problem!, key: const Key('session-problem')),
                  ?widget.nextStep,
                ],
              ),
            ),
          // Above the screen, since what tmux draws starts on a screen of its own: after a stop and a
          // start, what the agent redraws from before can otherwise be read as its answer now.
          if (session.startedAt case final started?)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: Space.normal, vertical: Space.tight),
              child: Text(
                '${session.task}, started ${clockTime(started.toIso8601String())}: anything its screen shows from before then '
                'is from an earlier start.',
                key: const Key('session-started'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          if (_earlier case final earlier?)
            Expanded(
              flex: 2,
              child: EarlierOutputPane(
                key: const Key('earlier-output'),
                earlier: earlier,
                scroll: _earlierScroll,
                onClose: _closeEarlier,
                onSelected: (text) => _paneSelection = text,
              ),
            ),
          if (widget.backend != null && _earlier == null)
            ColoredBox(
              color: widget.ground ?? TerminalLook.screen.background,
              child: Align(
                alignment: Alignment.centerLeft,
                child: ExcludeFocus(
                  child: TextButton.icon(
                    key: const Key('terminal-earlier-open'),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      foregroundColor: TerminalLook.screen.strong,
                    ),
                    onPressed: _openEarlier,
                    icon: const Icon(Icons.arrow_upward, size: Sizes.terminalText),
                    label: const Text('Earlier output'),
                  ),
                ),
              ),
            ),
          Expanded(
            flex: 3,
            child: ColoredBox(
              color: widget.ground ?? TerminalLook.screen.background,
              // On Windows the wheel is reported to tmux by the session itself; see
              // [Session.wheel]. Elsewhere the terminal answers it, as tmux asked it to.
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Listener(
                      // Shift+drag selects here whatever the program asked for, as in other terminals: the
                      // whole gesture, press and release included, then never reaches the program.
                      onPointerDown: (_) => _selection.setSuspendPointerInput(HardwareKeyboard.instance.isShiftPressed),
                      onPointerSignal: (event) {
                        if (event is! PointerScrollEvent || event.scrollDelta.dy == 0) return;
                        if (event.scrollDelta.dy < 0) _wheeledUp(-event.scrollDelta.dy);
                        // On Windows the wheel is reported to tmux by the session itself, where the program did not
                        // ask for the mouse; the terminal reports it itself where it did.
                        if (desk.isWindows && !session.terminal.mouseMode.reportScroll) {
                          session.wheel(up: event.scrollDelta.dy < 0);
                        }
                      },
                      child: WalkSecret(
                        child: CopiesAsShown(
                          terminal: session.terminal,
                          controller: _selection,
                          // Read-only once it is over, so keys typed at a dead session do not look like they went
                          // somewhere.
                          child: SessionTerminal(
                            session: session,
                            viewKey: const Key('terminal'),
                            scrollController: _scroll,
                            theme: switch (widget.ground) {
                              final ground? => TerminalLook.darkConsoleOn(ground),
                              null => TerminalLook.themeOf(context),
                            },
                            controller: _selection,
                            focusNode: widget.focusNode,
                            onKey: _key,
                            padding: const EdgeInsets.symmetric(horizontal: Sizes.terminalSide, vertical: Space.normal),
                            // On Windows every key, letters included, is read from the keyboard's own
                            // events: there the text-input path this widget uses elsewhere delivered
                            // Enter, Backspace and the page keys and no letter at all.
                            hardwareKeyboardOnly: desk.isWindows,
                            textStyle: const TerminalStyle(fontSize: Sizes.sessionText),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (_back)
                    Positioned(
                      right: Space.wide,
                      bottom: Space.wide,
                      child: FilledButton.tonalIcon(
                        key: const Key('terminal-jump-to-latest'),
                        onPressed: _toTheLatest,
                        icon: const Icon(Icons.arrow_downward),
                        label: const Text('Jump to latest'),
                      ),
                    ),
                ],
              ),
            ),
          ),
          TerminalPasteHint(ofTask: true, session: session),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.normal),
            child: TerminalCopyAsk(session: session),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.normal),
            child: TerminalLinks(session: session, onlyTheLogin: true),
          ),
          // Said under the terminal rather than in a tooltip, because it is the one fact
          // that decides whether somebody dares to close the window at all. Only while it runs:
          // under a session that has ended it would say the opposite of the banner.
          if (!over)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: Space.normal, vertical: Space.tight),
              child: Text(
                // Two facts, and the second is the one asked for by name: coming back has to
                // say what it can show. A figure is the honest form of that — a screen saying
                // *as much as we have* leaves somebody to guess whether the quiet hour is
                // missing or simply was quiet.
                'Closing this window leaves the session running; it ends when the work does. '
                'Coming back shows the last ${Session.scrollback} lines and no more.',
                key: const Key('leaving-is-safe'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
        ],
      );
    },
  );
}

/// Which sessions are open, and which one this is.
