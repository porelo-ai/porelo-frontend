import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xterm/xterm.dart';

import '../app/desk.dart';
import '../app/earlier_output.dart';
import '../app/fleet_backend.dart';
import '../app/session.dart';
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

  /// Whether the person has scrolled back from the latest line, and *Jump to latest* shows.
  bool _back = false;

  /// The session's earlier output, in the terminal's place while the person reads it; null otherwise.
  EarlierOutput? _earlier;

  /// The keyboard while the earlier output stands in the terminal's place.
  final _pane = FocusNode(debugLabel: 'earlier output');

  Session get session => widget.session;

  /// Whether the terminal held the keyboard when last told: a report goes out only on a change.
  late bool _focused;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_moved);
    _focused = widget.focusNode.hasFocus;
    widget.focusNode.addListener(_focusChanged);
  }

  /// The far end hears when the terminal gains and loses the keyboard, where it asked to.
  void _focusChanged() {
    final now = widget.focusNode.hasFocus;
    // Under the earlier output nothing is typed into the terminal unseen.
    if (now && _earlier != null) return _pane.requestFocus();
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

  /// Shows the earlier output in the terminal's place, which starts fetching when it is shown. Only the person's press
  /// of its button does: the terminal goes on underneath.
  void _openEarlier() {
    final backend = widget.backend;
    if (backend == null || _earlier != null) return;
    setState(() => _earlier = EarlierOutput(backend: backend, task: session.task, heldLines: Session.scrollback));
    _pane.requestFocus();
  }

  void _closeEarlier() {
    final earlier = _earlier;
    if (earlier == null) return;
    setState(() => _earlier = null);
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
      final earlier = _earlier;
      _earlier = null;
      earlier?.dispose();
      if (_pane.hasFocus) widget.focusNode.requestFocus();
      if (was) old.session.focused(gained: false);
      if (_focused) session.focused(gained: true);
    }
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_focusChanged);
    _earlier?.dispose();
    _selection.dispose();
    _scroll
      ..removeListener(_moved)
      ..dispose();
    _pane.dispose();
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
                '${session.shown}, started ${clockTime(started.toIso8601String())}: anything its screen shows from before then '
                'is from an earlier start.',
                key: const Key('session-started'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  // Covered, it is passed over by Tab; it stays focusable, so that a request for it reaches the pane.
                  child: Focus(
                    canRequestFocus: false,
                    skipTraversal: true,
                    includeSemantics: false,
                    descendantsAreTraversable: _earlier == null,
                    child: ExcludeSemantics(
                      excluding: _earlier != null,
                      child: Column(
                        children: [
                          if (widget.backend != null)
                            ColoredBox(
                              color: widget.ground ?? TerminalLook.screen.background,
                              child: Align(
                                alignment: Alignment.centerLeft,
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
                          Expanded(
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
                                      onPointerDown: (_) =>
                                          _selection.setSuspendPointerInput(HardwareKeyboard.instance.isShiftPressed),
                                      onPointerSignal: (event) {
                                        if (event is! PointerScrollEvent || event.scrollDelta.dy == 0) return;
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
                                            onKey: widget.onKey,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: Sizes.terminalSide,
                                              vertical: Space.normal,
                                            ),
                                            // On Windows every key, letters included, is read from the keyboard's own
                                            // events: there the text-input path this widget uses elsewhere delivered
                                            // Enter, Backspace and the page keys and no letter at all.
                                            hardwareKeyboardOnly: desk.isWindows,
                                            textStyle: TerminalStyle(fontSize: TerminalTextSize.of(context)),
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
                        ],
                      ),
                    ),
                  ),
                ),
                // Over the terminal, which keeps its size and goes on.
                if (_earlier case final earlier?)
                  Positioned.fill(
                    child: EarlierOutputPane(
                      key: const Key('earlier-output'),
                      earlier: earlier,
                      focusNode: _pane,
                      onKey: widget.onKey,
                      onClose: _closeEarlier,
                    ),
                  ),
              ],
            ),
          ),
          // Of the terminal alone; its room stays, so the terminal keeps its size.
          Visibility(
            visible: _earlier == null,
            maintainState: true,
            maintainAnimation: true,
            maintainSize: true,
            child: TerminalPasteHint(ofTask: true, session: session),
          ),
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
