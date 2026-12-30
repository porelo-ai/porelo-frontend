import 'dart:async';

import 'package:flutter/rendering.dart' show RenderProxyBox;
import 'package:material_ui/material_ui.dart';

import '../../app/commands.dart';
import '../command_menu.dart' show MenuEntry, MenuReadOut, keptOffTheEdges, keptWhileOpen;
import '../../app/settings.dart';
import '../tokens.dart';

/// A log's entry by its file alone, never its folder.
String logFileWords(Command command) {
  final at = command.label.indexOf(': ');
  if (at < 0) return command.label;
  final file = command.label.substring(at + 2).split(RegExp(r'[/\\]')).last;
  return file.isEmpty ? command.label : file;
}

/// The zoom as a browser shows it: smaller, the size in force (pressed, the usual size), larger. The menu closes
/// when the window is drawn at another size, as it does when the window is resized; the keys say how to go on
/// without it: Ctrl+Minus, Ctrl+0 and Ctrl+Plus.
class ZoomRow extends StatelessWidget {
  /// Constructor taking the settings the zoom is kept in, and the focus the reset button takes where one is given.
  const ZoomRow({required this.settings, this.focus, super.key});

  /// What holds the zoom in force.
  final Settings settings;

  /// What the reset button takes the keyboard with, where the keyboard opened the menu.
  final FocusNode? focus;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: settings,
    builder: (context, _) {
      final percent = settings.zoomPercent;
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.normal),
        // Wraps rather than overflows where a narrow, zoomed window leaves it less room than its words and buttons.
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: Space.small,
          children: [
            const Text('Zoom'),
            IconButton(
              key: const Key('zoom-out'),
              tooltip: 'Smaller (Ctrl+Minus)',
              icon: const Icon(Icons.remove),
              onPressed: percent > Settings.zoomSteps.first ? settings.zoomOut : null,
            ),
            Tooltip(
              message: 'Usual size (Ctrl+0)',
              child: TextButton(
                key: const Key('zoom-reset'),
                focusNode: focus,
                onPressed: settings.zoomReset,
                child: Text('$percent %'),
              ),
            ),
            IconButton(
              key: const Key('zoom-in'),
              tooltip: 'Larger (Ctrl+Plus)',
              icon: const Icon(Icons.add),
              onPressed: percent < Settings.zoomSteps.last ? settings.zoomIn : null,
            ),
          ],
        ),
      );
    },
  );
}

/// Its child, asking for no width of its own: a menu is as wide as its other entries, and the child wraps in that.
class _NoWidthOfItsOwn extends SingleChildRenderObjectWidget {
  const _NoWidthOfItsOwn({required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderNoWidthOfItsOwn();
}

class _RenderNoWidthOfItsOwn extends RenderProxyBox {
  @override
  double computeMinIntrinsicWidth(double height) => 0;

  @override
  double computeMaxIntrinsicWidth(double height) => 0;
}

/// The settings menu, the tune icon: what has alternatives (appearance, refresh, log level, traces, the logs) is one
/// entry opening a submenu of them, the one in force checked; the rest are single entries. The commands keep their
/// whole labels for the finder; the menu shows only the part after the group's name.
class OptionsMenu extends StatefulWidget {
  /// Constructor taking the commands the menu lists and the focus nodes the window owns for it.
  const OptionsMenu({
    required this.commands,
    required this.settings,
    required this.optionsFocus,
    required this.firstChoiceFocus,
    super.key,
  });

  /// Every command; the menu keeps those homed in the title bar.
  final List<Command> commands;

  /// What holds the zoom the menu's first entry shows.
  final Settings settings;

  /// The menu's button, which the menu leads the arrow keys from, and gives the keyboard back to once closed.
  final FocusNode optionsFocus;

  /// The menu's first entry, the zoom in force, which takes the keyboard when the keyboard opens the menu, as a popup's
  /// first entry did; it is never disabled, and a submenu given the keyboard would open at once.
  final FocusNode firstChoiceFocus;

  @override
  State<OptionsMenu> createState() => _OptionsMenuState();
}

class _OptionsMenuState extends State<OptionsMenu> {
  /// Whether a pointer pressed the settings menu's button since the menu last opened.
  var _byPointer = false;

  /// The entries the open menu was opened with, which stay while it is open; null while it is closed.
  List<Command>? _openedWith;

  List<Command> get _offered => [
    for (final command in widget.commands)
      if (command.home == Home.appBar) command,
  ];

  void _closed() {
    if (mounted) setState(() => _openedWith = null);
  }

  /// Gives the menu's first entry the keyboard only where the keyboard opened it: a menu a pointer opened shows no
  /// entry as focused, so Enter must not press one. Once the menu closes, its focus scope gives the keyboard back to
  /// where it was.
  void _opened() {
    setState(() => _openedWith = _offered);
    final byPointer = _byPointer;
    _byPointer = false;
    if (byPointer) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.firstChoiceFocus.context != null) widget.firstChoiceFocus.requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) {
    final openedWith = _openedWith;
    final shown = openedWith == null ? _offered : keptWhileOpen(openedWith, _offered);
    List<Command> inGroup(String group) => [
      for (final command in shown)
        if (command.group == group) command,
    ];
    final options = inGroup('Options');
    final logs = inGroup(logsGroup);
    bool startsWith(Command command, String prefix) => command.id.startsWith(prefix);

    String? why(Command command) => command.available ? null : 'Unavailable: ${command.unavailable}';

    // One of several alternatives keeps the mark's place before its words; one alone has it behind them, as the arrow
    // of a submenu stands, so that every line of the menu begins at the same place.
    Widget entry(Command command, String label, {bool? mark, bool on = false}) => MenuEntry(
      entryKey: Key(command.id),
      leadingIcon: mark == null ? null : Icon(mark ? Icons.check : null),
      trailingIcon: on ? const Icon(Icons.check) : null,
      said: [label, ?why(command)].join('\n'),
      onPressed: command.available ? command.run : null,
      child: Semantics(hint: why(command), child: Text(label)),
    );
    String after(Command command) {
      final at = command.label.indexOf(': ');
      return at < 0 ? command.label : command.label.substring(at + 2);
    }

    // Why a block keeps a level of its own, which is a sentence of any length.
    Widget reason(Command command) => MenuEntry(
      entryKey: Key(command.id),
      said: after(command),
      overflowAxis: Axis.vertical,
      leadingIcon: const Icon(null),
      onPressed: null,
      child: _NoWidthOfItsOwn(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.tight),
          child: Text(after(command)),
        ),
      ),
    );

    Widget submenu(String name, List<Widget> children) => SubmenuButton(
      menuChildren: children,
      child: Semantics(button: true, child: Text(name)),
    );
    String fileOf(Command command) => logFileWords(command);

    final appearance = options.where((command) => startsWith(command, 'appearance.')).toList();
    final refresh = options.where((command) => startsWith(command, 'refresh.every/')).toList();
    final others = options.where((command) => !appearance.contains(command) && !refresh.contains(command));
    final levels = logs.where((command) => startsWith(command, 'log.level.'));
    final traces = logs.where((command) => startsWith(command, 'traces.'));
    final files = logs.where((command) => command.id == 'log.window' || startsWith(command, 'log.block '));

    return MediaQuery(
      data: keptOffTheEdges(MediaQuery.of(context)),
      child: MenuReadOut(
        child: MenuAnchor(
          menuChildren: [
            ZoomRow(settings: widget.settings, focus: widget.firstChoiceFocus),
            if (appearance.isNotEmpty)
              submenu('Appearance', [for (final c in appearance) entry(c, after(c), mark: c.checked ?? false)]),
            if (refresh.isNotEmpty)
              submenu('Refresh automatically', [for (final c in refresh) entry(c, after(c), mark: c.checked ?? false)]),
            for (final c in others) entry(c, c.label, on: c.checked ?? false),
            if (levels.isNotEmpty)
              submenu('Log level', [
                for (final c in levels)
                  if (startsWith(c, 'log.level.kept ')) reason(c) else entry(c, after(c), mark: c.checked ?? false),
              ]),
            if (traces.isNotEmpty)
              submenu('Traces', [for (final c in traces) entry(c, after(c), mark: c.checked ?? false)]),
            if (files.isNotEmpty) submenu(logsGroup, [for (final c in files) entry(c, fileOf(c))]),
          ],
          // Opened from the keyboard, the arrows walk the menu from its button, never the page behind it.
          childFocusNode: widget.optionsFocus,
          onOpen: _opened,
          onClose: _closed,
          builder: (context, controller, _) => Listener(
            onPointerDown: (_) => _byPointer = true,
            // The press's tap, which opens the menu, runs right after its release; a press that opens nothing, as one slid
            // off the button, leaves no mark for the keyboard's next opening.
            onPointerUp: (_) => scheduleMicrotask(() => _byPointer = false),
            onPointerCancel: (_) => _byPointer = false,
            child: IconButton(
              key: const Key('options-menu'),
              focusNode: widget.optionsFocus,
              tooltip: 'Options',
              icon: const Icon(Icons.tune),
              onPressed: () => controller.isOpen ? controller.close() : controller.open(),
            ),
          ),
        ),
      ),
    );
  }
}
