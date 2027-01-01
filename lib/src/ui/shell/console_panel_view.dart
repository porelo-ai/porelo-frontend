import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart' show taskNameShown;

import '../../app/console_panel.dart';
import '../../app/fleet_backend.dart';
import '../../app/session.dart';
import '../protected_words.dart';
import '../session_view.dart';
import '../terminal_look.dart';
import '../tokens.dart';

/// Whether [event] is a plain F6, the key that moves the keyboard between the side panel and the page beside it.
bool isPanelSwitch(KeyEvent event) {
  if (event.logicalKey != LogicalKeyboardKey.f6) return false;
  final keys = HardwareKeyboard.instance;
  return !keys.isControlPressed && !keys.isShiftPressed && !keys.isAltPressed && !keys.isMetaPressed;
}

/// Where the side panel stands in [room], the width beside the tree: [wanted] wide, but never so wide that the page
/// beside it keeps less than [Sizes.pageBesideConsole]; where [room] cannot hold that page and the narrowest panel, the
/// panel covers the page at the whole width.
({double width, bool covers}) consolePanelPlace(double wanted, double room) {
  if (room < Sizes.consolePanelNarrowest + Sizes.pageBesideConsole) return (width: room, covers: true);
  return (width: math.min(wanted, room - Sizes.pageBesideConsole), covers: false);
}

/// The window's side panel with one task's console: its head, as the analysis page's design draws it, and the agent's
/// terminal, typed into directly; its left edge is dragged, or moved with the arrow keys, between its narrowest and
/// widest. F6 anywhere in it moves the keyboard to the page beside it and never reaches the agent.
class ConsolePanelView extends StatelessWidget {
  /// Takes the panel, its session, the terminal's keyboard and what its buttons and F6 do.
  const ConsolePanelView({
    required this.panel,
    required this.session,
    required this.terminalFocus,
    required this.onClose,
    required this.onOpenTaskPage,
    required this.onToPage,
    required this.width,
    this.covers = false,
    this.backend,
    this.protection,
    super.key,
  });

  /// Whether it covers the page, as wide as the page area: its edge then moves nothing and takes no keyboard.
  final bool covers;

  /// How wide it stands now: the panel's width, or less where the window holds less.
  final double width;

  /// Which task, whose agent and how wide.
  final ConsolePanel panel;

  /// The session shown, or null while it is being opened.
  final Session? session;

  /// The daemon of the task's machine, for the terminal's earlier output.
  final FleetBackend? backend;

  /// What the sign beside the task's name reads; null where the machine does not list the task.
  final TaskProtection? protection;

  /// The terminal's keyboard.
  final FocusNode terminalFocus;

  /// The X.
  final VoidCallback onClose;

  /// *Open on the Task page*.
  final VoidCallback onOpenTaskPage;

  /// F6: the keyboard to the page beside it.
  final VoidCallback onToPage;

  KeyEventResult _switch(KeyEvent event) {
    if (!isPanelSwitch(event)) return KeyEventResult.ignored;
    if (event is KeyDownEvent) onToPage();
    // Down, repeat and up alike, so no part of the key reaches the terminal.
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final dark = TerminalLook.coloursOf(context);
    final page = Theme.of(context);
    const console = TerminalLook.screen;
    return Theme(
      // Dark through and through, its words and icons too: the page's light theme would draw them dark on dark.
      data: page.copyWith(
        colorScheme: dark,
        brightness: Brightness.dark,
        textTheme: page.textTheme.apply(bodyColor: console.text, displayColor: console.text),
        iconTheme: page.iconTheme.copyWith(color: console.text),
      ),
      child: Focus(
        // F6 from the head's buttons or the edge; the terminal answers it itself, below.
        onKeyEvent: (_, event) => _switch(event),
        skipTraversal: true,
        child: SizedBox(
          key: const Key('console-panel'),
          width: width,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _Edge(panel: panel, shown: width, inert: covers),
              Expanded(
                // A surface of its own, so plain words under it, such as the paste hint, take the dark theme's colours.
                child: Material(
                  color: Primitives.panelGround,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      ColoredBox(
                        color: Primitives.panelHead,
                        child: _Head(
                          panel: panel,
                          session: session,
                          protection: protection,
                          onClose: onClose,
                          onOpenTaskPage: onOpenTaskPage,
                        ),
                      ),
                      if (session != null)
                        ColoredBox(
                          color: Primitives.panelHead,
                          child: SizedBox(
                            height: Sizes.terminalTextLine,
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: Padding(
                                padding: const EdgeInsets.only(right: Space.normal),
                                child: TerminalTextButtons(keyboard: terminalFocus, color: console.strong),
                              ),
                            ),
                          ),
                        ),
                      Divider(height: Sizes.divider, thickness: Sizes.divider, color: TerminalLook.screen.edge),
                      Expanded(
                        child: switch (session) {
                          final shown? => SessionView(
                            key: ValueKey<Session>(shown),
                            session: shown,
                            backend: backend,
                            focusNode: terminalFocus,
                            onKey: (_, event) => _switch(event),
                            ground: Primitives.panelGround,
                          ),
                          null => const SizedBox.shrink(),
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The panel's head: whose console, which task and whether it is live, *Open on the Task page* and X.
class _Head extends StatelessWidget {
  const _Head({
    required this.panel,
    required this.session,
    required this.protection,
    required this.onClose,
    required this.onOpenTaskPage,
  });

  final ConsolePanel panel;
  final Session? session;
  final TaskProtection? protection;
  final VoidCallback onClose;
  final VoidCallback onOpenTaskPage;

  @override
  Widget build(BuildContext context) {
    const console = TerminalLook.screen;
    final text = Theme.of(context).textTheme;
    final named = 'task ${session?.shown ?? taskNameShown([panel.task?.name])}';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.normal, vertical: Space.small),
      child: Row(
        children: <Widget>[
          Icon(Icons.terminal, color: console.muted),
          const SizedBox(width: Space.small),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  'Console · ${panel.agent}',
                  key: const Key('console-panel-title'),
                  overflow: TextOverflow.ellipsis,
                  style: text.titleSmall?.copyWith(color: console.strong, fontWeight: FontWeight.w600),
                ),
                ListenableBuilder(
                  listenable: Listenable.merge([protection?.fleet]),
                  builder: (context, _) {
                    final muted = text.bodySmall?.copyWith(color: console.muted);
                    const key = Key('console-panel-task');
                    final protection = this.protection;
                    if (protection == null || !protection.lacks) {
                      return Text('$named · live', key: key, overflow: TextOverflow.ellipsis, style: muted);
                    }
                    // A long name is cut before the sign, which always stays.
                    return Row(
                      key: key,
                      children: [
                        Flexible(
                          flex: 4,
                          child: Text(named, overflow: TextOverflow.ellipsis, style: muted),
                        ),
                        protection.sign,
                        Flexible(
                          child: Text(' · live', overflow: TextOverflow.ellipsis, style: muted),
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(width: Space.small),
          OutlinedButton(
            key: const Key('console-panel-task-page'),
            onPressed: onOpenTaskPage,
            style: OutlinedButton.styleFrom(
              foregroundColor: console.strong,
              side: BorderSide(color: console.muted),
            ),
            child: const Text('Open on the Task page'),
          ),
          const SizedBox(width: Space.small),
          IconButton(
            key: const Key('console-panel-close'),
            tooltip: 'Close the console',
            onPressed: onClose,
            color: console.strong,
            icon: const Icon(Icons.close),
          ),
        ],
      ),
    );
  }
}

/// The panel's left edge: dragged with the pointer, or moved with Left and Right while it holds the keyboard.
class _Edge extends StatefulWidget {
  const _Edge({required this.panel, required this.shown, required this.inert});

  final ConsolePanel panel;

  /// The width shown, which a move starts from: the panel's own may be more than the window holds.
  final double shown;

  /// Covering the page, the panel is as wide as it can be shown, and a move would change only what is kept.
  final bool inert;

  @override
  State<_Edge> createState() => _EdgeState();
}

class _EdgeState extends State<_Edge> {
  bool _focused = false;

  /// The width the pointer asks for while it drags, from the width shown when it started: the edge follows the
  /// pointer even where several moves come before the panel is drawn again.
  double? _dragged;

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final panel = widget.panel;
    final step = switch (event.logicalKey) {
      // The edge is the panel's left side: to the left widens it.
      LogicalKeyboardKey.arrowLeft => Sizes.consolePanelStep,
      LogicalKeyboardKey.arrowRight => -Sizes.consolePanelStep,
      _ => 0.0,
    };
    if (step == 0) return KeyEventResult.ignored;
    panel.widen(widget.shown + step);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final panel = widget.panel;
    // A thin line along the panel with a grip in its middle, as drawn.
    final drawn = SizedBox(
      width: Sizes.consolePanelEdge,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          Positioned(top: 0, bottom: 0, right: 0, width: 1, child: ColoredBox(color: TerminalLook.screen.edge)),
          Container(
            width: 3,
            height: 40,
            decoration: BoxDecoration(
              color: _focused ? Theme.of(context).colorScheme.primary : TerminalLook.screen.muted,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ],
      ),
    );
    if (widget.inert) return drawn;
    return Semantics(
      label: 'Width of the console',
      slider: true,
      value: '${widget.shown.round()} pixels',
      child: Focus(
        key: const Key('console-panel-edge'),
        onKeyEvent: _key,
        onFocusChange: (focused) => setState(() => _focused = focused),
        child: MouseRegion(
          cursor: SystemMouseCursors.resizeColumn,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: (_) => _dragged = widget.shown,
            onHorizontalDragUpdate: (details) {
              final asked = (_dragged ?? widget.shown) - details.delta.dx;
              _dragged = asked;
              panel.widen(asked);
            },
            onHorizontalDragEnd: (_) => _dragged = null,
            onHorizontalDragCancel: () => _dragged = null,
            child: drawn,
          ),
        ),
      ),
    );
  }
}
