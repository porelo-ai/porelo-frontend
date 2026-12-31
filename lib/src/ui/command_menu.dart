import 'dart:async';
import 'dart:ui' show DisplayFeature, DisplayFeatureState, DisplayFeatureType;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../app/commands.dart';
import 'told_parts.dart' show PotentiallyInsecureSign;
import 'tokens.dart';

/// The commands one thing offers, as one menu.
///
/// One menu rather than a button each: a row with five actions is wider than the pane, and icons
/// say nothing about what they do. What cannot be run stays in the menu, grayed out, carrying the
/// reason — a row whose actions disappear reads as a row with nothing to offer.
///
/// A command that names a [Command.submenu] stands in that submenu, so a thing with many commands shows the few a
/// person reaches for most and the rest by what they do; a command that names none stands in the menu itself.
class CommandMenu extends StatefulWidget {
  /// Constructor taking what to offer and what to say it is for.
  const CommandMenu({
    required this.commands,
    required this.tooltip,
    this.highlight,
    this.onShown,
    this.enabled = true,
    super.key,
  });

  /// Whether this menu may be opened; historical rows keep it disabled.
  final bool enabled;

  /// What this thing can do, runnable or not.
  final List<Command> commands;

  /// What the button says it is for.
  final String tooltip;

  /// The command the finder went to. When it is one of these, the menu opens with it marked.
  final String? highlight;

  /// Called once the menu has opened on [highlight].
  final VoidCallback? onShown;

  @override
  State<CommandMenu> createState() => _CommandMenuState();
}

/// A row in which a right click opens the row's own [CommandMenu], at the pointer.
///
/// The same menu as the row's button, rather than a copy of its entries: its submenus, its following of the view and
/// its guard against another row drawn in its place are then the button's own.
class CommandMenuArea extends StatefulWidget {
  /// Constructor taking the row.
  const CommandMenuArea({required this.child, this.enabled = true, super.key});

  /// The row, holding its menu.
  final Widget child;

  /// Whether a right click opens anything.
  final bool enabled;

  @override
  State<CommandMenuArea> createState() => _CommandMenuAreaState();
}

class _CommandMenuAreaState extends State<CommandMenuArea> {
  _CommandMenuState? _menu;

  @override
  Widget build(BuildContext context) => GestureDetector(
    // A screen reader has no right click, and would be told of a press here that does nothing.
    excludeFromSemantics: true,
    onSecondaryTapDown: widget.enabled ? (details) => _menu?._openAt(details.globalPosition) : null,
    child: widget.child,
  );
}

/// How a submenu none of whose entries can run is read out.
const _allUnavailable = 'none of its entries can run now';

class _CommandMenuState extends State<CommandMenu> {
  final _controller = MenuController();
  final _anchor = GlobalKey();
  final _button = FocusNode(debugLabel: 'command menu');
  final _first = FocusNode(debugLabel: 'command menu first entry');
  final _marked = FocusNode(debugLabel: 'command menu marked entry');
  final _submenus = <String, MenuController>{};
  final _place = _MenuPlace();
  _CommandMenuAreaState? _area;
  String? _openedFor;

  /// The entry the open menu was opened on for the finder, which stays marked while it is open, after the finder
  /// has been told.
  String? _marking;
  var _byPointer = false;

  /// What the menu is for: its key and the thing its tooltip names. A list that draws another row in this one's place
  /// keeps this State, and an open menu then offers nothing of that row.
  (Key?, String) get _subject => (widget.key, widget.tooltip);

  /// What the open menu was opened for.
  (Key?, String)? _openedAs;

  /// The entries the open menu was opened with: an entry stays where it was while the menu is open, and one whose
  /// command is gone since is drawn grey.
  List<Command> _opened = const [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final area = context.findAncestorStateOfType<_CommandMenuAreaState>();
    if (area != _area) {
      if (_area?._menu == this) _area?._menu = null;
      _area = area?.._menu = this;
    }
  }

  @override
  void dispose() {
    if (_area?._menu == this) _area?._menu = null;
    _button.dispose();
    _first.dispose();
    _marked.dispose();
    super.dispose();
  }

  List<Command> get _visible => widget.commands.where((command) => command.visible).toList();

  String? get _mine => _visible.any((command) => command.id == widget.highlight) ? widget.highlight : null;

  /// Opens the menu for the thing it is for now, marking [marking].
  ///
  /// What it opens for is taken after the opening: opening a menu still open closes it first, and that closing
  /// forgets what the open one was for.
  void _openFor({Offset? position, String? marking}) {
    _place.release();
    _controller.open(position: position);
    setState(() {
      _openedAs = _subject;
      _opened = _visible;
      _marking = marking;
    });
    // Held only once the opening is drawn: a row brought into view for it has moved by then.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _controller.isOpen) _place.hold();
    });
  }

  void _openAt(Offset global) {
    if (!mounted || !widget.enabled || _visible.isEmpty) return;
    final box = _anchor.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    _byPointer = true;
    _openFor(position: box.globalToLocal(global));
  }

  void _toggle() {
    if (_controller.isOpen) return _controller.close();
    _openFor();
  }

  /// Gives the first entry the keyboard only where the keyboard opened the menu: one the pointer opened shows no
  /// entry as focused, so Enter must not press one.
  void _onOpen() {
    final byPointer = _byPointer;
    _byPointer = false;
    if (byPointer) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusFirst();
    });
  }

  /// Gives the keyboard to the menu's first row that takes it.
  void _focusFirst() {
    if (!_controller.isOpen || _first.context == null) return;
    _first.requestFocus();
    // A submenu opens as soon as its row has the keyboard: the keyboard lands on the row, and the person opens it.
    FocusManager.instance.applyFocusChangesIfNeeded();
    for (final submenu in _submenus.values) {
      if (submenu.isOpen) submenu.close();
    }
  }

  void _onClose() {
    // A closing that ends after the menu opened again belongs to the menu that was, not to this one.
    if (!mounted || _controller.isOpen) return;
    _place.release();
    setState(() {
      _openedAs = null;
      _opened = const [];
      _marking = null;
    });
  }

  /// Runs [id] as the view offers it now, and only for the thing the menu was opened for.
  void _press((Key?, String)? openedAs, String id) {
    if (!mounted || openedAs != _subject) return;
    for (final command in widget.commands) {
      if (command.id == id && command.visible && command.available) command.run();
    }
  }

  /// Opens the menu on [id], and the submenu that holds it, then marks it: the finder is told only once the person
  /// can see where it went.
  void _openOn(String id) {
    final submenu = _visible.where((command) => command.id == id).firstOrNull?.submenu;
    // A menu closed or turned off meanwhile is not opened again, and the finder is not told of what nobody saw.
    bool stillOpening() => mounted && widget.enabled && _controller.isOpen && _marking == id;
    void mark() {
      if (!stillOpening()) return;
      _marked.requestFocus();
      // Settled now rather than at the end of the frame, so whoever is told finds the entry focused.
      FocusManager.instance.applyFocusChangesIfNeeded();
      widget.onShown?.call();
    }

    void next(VoidCallback then) {
      SchedulerBinding.instance
        ..addPostFrameCallback((_) => then())
        ..scheduleFrame();
    }

    _byPointer = true;
    // The row is brought into view first: a menu opened on a row scrolled out of sight is opened nowhere a person
    // looks.
    unawaited(Scrollable.ensureVisible(context));
    _openFor(marking: id);
    next(() {
      if (!stillOpening()) return;
      if (submenu == null) return mark();
      _submenus[submenu]?.open();
      next(mark);
    });
  }

  /// The entries as they are drawn now: while open, those it was opened with, each as the view offers it now.
  List<Command> _shown() {
    final openedAs = _openedAs;
    if (openedAs == null) return _visible;
    return keptWhileOpen(_opened, openedAs == _subject ? _visible : const []);
  }

  @override
  Widget build(BuildContext context) {
    // An open menu stays while it is open, its entries no longer offered, rather than vanishing half-open.
    if (_visible.isEmpty && _openedAs == null) return const SizedBox.shrink();
    final mine = _mine;
    if (widget.enabled && mine != null && mine != _openedFor) {
      _openedFor = mine;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.enabled && _mine == mine) _openOn(mine);
      });
    }
    if (mine == null) _openedFor = null;
    final openedAs = _openedAs;
    var first = true;
    FocusNode? firstOf({required bool focusable}) {
      if (!first || !focusable) return null;
      first = false;
      return _first;
    }

    // Fixed at the opening: handed on to an entry unlocked later, it would take the keyboard there with it.
    bool freeAtTheOpening(Command command) =>
        openedAs == null ? command.available : _opened.any((opened) => opened.id == command.id && opened.available);

    final marking = _marking;
    Widget entry(Command command, {FocusNode? focusNode}) => _entry(
      context,
      command,
      marked: command.id == marking,
      focusNode: command.id == marking ? _marked : focusNode,
      onPressed: () => _press(openedAs, command.id),
    );

    return MediaQuery(
      data: keptOffTheEdges(MediaQuery.of(context)),
      child: MenuReadOut(
        child: _HeldInPlace(
          place: _place,
          child: MenuAnchor(
            controller: _controller,
            consumeOutsideTap: true,
            crossAxisUnconstrained: false,
            childFocusNode: _button,
            onOpen: _onOpen,
            onClose: _onClose,
            menuChildren: [
              for (final (name, commands) in commandMenuLayout(_shown()))
                if (name == null)
                  entry(commands.single, focusNode: firstOf(focusable: freeAtTheOpening(commands.single)))
                else
                  _submenu(
                    context,
                    name,
                    commands,
                    controller: _submenus.putIfAbsent(name, MenuController.new),
                    focusNode: firstOf(focusable: true),
                    entries: [for (final command in commands) entry(command)],
                  ),
            ],
            builder: (context, controller, _) => _WithItsRow(
              place: _place,
              child: Listener(
                key: _anchor,
                onPointerDown: (_) => _byPointer = true,
                // The press's tap, which opens the menu, runs right after its release; a press that opens nothing
                // leaves no mark for the keyboard's next opening.
                onPointerUp: (_) => scheduleMicrotask(() => _byPointer = false),
                onPointerCancel: (_) => _byPointer = false,
                // Whoever opened it, the arrows lead from the button into the open menu, never to the page behind it.
                child: Actions(
                  actions: {DirectionalFocusIntent: _IntoTheMenu(this)},
                  child: IconButton(
                    focusNode: _button,
                    tooltip: widget.tooltip,
                    icon: const Icon(Icons.more_vert, size: Sizes.rowIcon),
                    onPressed: widget.enabled ? _toggle : null,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Where an open menu stays while its row moves.
///
/// Flutter measures a menu's place at its button anew in every frame, so a list that sorts itself would take the open
/// menu along, from under the pointer.
class _MenuPlace {
  _RenderHeldInPlace? _measured;
  Offset? _held;

  /// Keeps the menu where its button is now.
  void hold() => _held = _measured?.localToGlobal(Offset.zero);

  /// Lets the menu stand at its button again.
  void release() => _held = null;

  /// How far the button has moved away from the held place, in its own measure.
  Offset get _back => switch ((_held, _measured)) {
    (final held?, final measured?) => measured.globalToLocal(held),
    _ => Offset.zero,
  };
}

/// Tells whoever measures [child] the held place; it is drawn and pressed where it is.
class _HeldInPlace extends SingleChildRenderObjectWidget {
  const _HeldInPlace({required this.place, super.child});

  final _MenuPlace place;

  @override
  RenderObject createRenderObject(BuildContext context) => place._measured = _RenderHeldInPlace(place);
}

class _RenderHeldInPlace extends RenderProxyBox {
  _RenderHeldInPlace(this._place);

  final _MenuPlace _place;

  @override
  void applyPaintTransform(RenderObject child, Matrix4 transform) {
    final Offset(:dx, :dy) = _place._back;
    transform.translateByDouble(dx, dy, 0, 1);
  }
}

/// Takes the held place back for the button itself, which moves with its row.
class _WithItsRow extends SingleChildRenderObjectWidget {
  const _WithItsRow({required this.place, super.child});

  final _MenuPlace place;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderWithItsRow(place);
}

class _RenderWithItsRow extends RenderProxyBox {
  _RenderWithItsRow(this._place);

  final _MenuPlace _place;

  @override
  void applyPaintTransform(RenderObject child, Matrix4 transform) {
    final Offset(:dx, :dy) = _place._back;
    transform.translateByDouble(-dx, -dy, 0, 1);
  }
}

/// The entries an open menu shows: those it was [opened] with, each as it is offered [now], and one no longer offered
/// locked.
List<Command> keptWhileOpen(List<Command> opened, List<Command> now) => [
  for (final was in opened)
    now.where((each) => each.id == was.id).firstOrNull ??
        Command(
          id: was.id,
          label: was.label,
          group: was.group,
          home: was.home,
          danger: was.danger,
          insecure: was.insecure,
          submenu: was.submenu,
          checked: was.checked,
          unavailable: 'no longer offered here',
          run: () {},
        ),
];

/// One entry of a menu, which leaves the open menu as it is while entries are locked and unlocked under it.
///
/// Flutter closes every open submenu as soon as any entry beside it is locked or unlocked, since it takes that for the
/// keyboard moving on, and it gives the keyboard of an entry that is locked itself to another one. Keys meant for the
/// entry a person sees marked would then run something else.
class MenuEntry extends StatefulWidget {
  /// Constructor taking what the entry says and what it runs, or null while it is locked.
  const MenuEntry({
    required this.entryKey,
    required this.said,
    required this.child,
    required this.onPressed,
    this.focusNode,
    this.leadingIcon,
    this.trailingIcon,
    this.overflowAxis = Axis.horizontal,
    super.key,
  });

  /// What the entry itself is found by.
  final Key entryKey;

  /// What the entry says to a screen reader while it keeps the keyboard though it is locked.
  final String said;

  /// What the entry says.
  final Widget child;

  /// What it runs, or null while it is locked.
  final VoidCallback? onPressed;

  /// What it takes the keyboard with, where whoever opens the menu gives it.
  final FocusNode? focusNode;

  /// What stands before its words.
  final Widget? leadingIcon;

  /// What stands behind its words.
  final Widget? trailingIcon;

  /// The way its words may run out of room.
  final Axis overflowAxis;

  @override
  State<MenuEntry> createState() => _MenuEntryState();
}

class _MenuEntryState extends State<MenuEntry> {
  /// Its own, so what Flutter closes on a lock is what hangs on this entry: nothing.
  final _own = MenuController();
  FocusNode? _made;

  /// Whether it was locked while it had the keyboard, which it then keeps until the person moves on.
  var _held = false;

  FocusNode get _focus => widget.focusNode ?? (_made ??= FocusNode(debugLabel: 'menu entry'));

  @override
  void didUpdateWidget(MenuEntry old) {
    super.didUpdateWidget(old);
    if (widget.onPressed != null) {
      _held = false;
    } else if (old.onPressed != null) {
      _held = (old.focusNode ?? _made)?.hasPrimaryFocus ?? false;
    }
  }

  @override
  void dispose() {
    _made?.dispose();
    super.dispose();
  }

  void _focusChanged(bool focused) {
    // The keyboard came to this entry, so a submenu open beside it closes.
    if (focused) return MenuController.maybeOf(context)?.closeChildren();
    if (_held && mounted) setState(() => _held = false);
  }

  @override
  Widget build(BuildContext context) {
    final locked = Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.38);
    final entry = RawMenuAnchorGroup(
      controller: _own,
      child: MenuItemButton(
        key: widget.entryKey,
        focusNode: _focus,
        overflowAxis: widget.overflowAxis,
        leadingIcon: widget.leadingIcon,
        trailingIcon: widget.trailingIcon,
        onFocusChange: _focusChanged,
        closeOnActivate: !_held,
        onPressed: widget.onPressed ?? (_held ? () {} : null),
        // Drawn as Flutter draws a locked entry.
        style: _held ? MenuItemButton.styleFrom(foregroundColor: locked, iconColor: locked) : null,
        // Flutter hands an entry on as a mere text.
        child: Semantics(button: true, child: widget.child),
      ),
    );
    // Flutter would hand on an entry that takes a press, which a locked one does not.
    return Semantics(
      container: _held,
      excludeSemantics: _held,
      button: _held ? true : null,
      enabled: _held ? false : null,
      focused: _held ? true : null,
      label: _held ? widget.said : null,
      child: entry,
    );
  }
}

/// Hands on to a screen reader what [child] opens over the page.
///
/// Flutter hangs what is open on a mark at the place it was opened from. The marks of several such places in one list
/// run together into one, and what the others open is then left out. In a node of its own each place keeps its mark.
class MenuReadOut extends StatelessWidget {
  /// Constructor taking what opens something over the page.
  const MenuReadOut({required this.child, super.key});

  /// The menu or the list to choose from, with the button that opens it.
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(container: true, child: child);
}

/// [window] with a strip along each edge that a menu keeps clear of: Flutter pushes a menu flush against the edge, where
/// its outline is cut off, and reads no padding set around it, only the parts of the screen it has to avoid.
MediaQueryData keptOffTheEdges(MediaQueryData window) {
  final Size(:width, :height) = window.size;
  DisplayFeature strip(double left, double top, double right, double bottom) => DisplayFeature(
    bounds: Rect.fromLTRB(left, top, right, bottom),
    type: DisplayFeatureType.unknown,
    state: DisplayFeatureState.unknown,
  );
  return window.copyWith(
    displayFeatures: [
      ...window.displayFeatures,
      strip(0, 0, Space.small, height),
      strip(width - Space.small, 0, width, height),
      strip(0, 0, width, Space.small),
      strip(0, height - Space.small, width, height),
    ],
  );
}

/// An arrow key on the button of an open menu, which gives the keyboard to the menu's first row.
class _IntoTheMenu extends Action<DirectionalFocusIntent> {
  _IntoTheMenu(this._menu);

  final _CommandMenuState _menu;

  @override
  bool isEnabled(DirectionalFocusIntent intent) => _menu.mounted && _menu._controller.isOpen;

  @override
  void invoke(DirectionalFocusIntent intent) => _menu._focusFirst();
}

/// A menu's entries in the order they stand: an entry without a submenu where it comes, a submenu where its name
/// first comes with its entries in their order, and an entry that takes something away last, so it is never pressed
/// in passing. A submenu with nothing offered is left out.
List<(String?, List<Command>)> commandMenuLayout(List<Command> commands) {
  final layout = <(String?, List<Command>)>[];
  final submenus = <String, List<Command>>{};
  final last = <Command>[];
  for (final command in commands.where((command) => command.visible)) {
    final name = command.submenu;
    if (name == null) {
      if (command.danger) {
        last.add(command);
      } else {
        layout.add((null, [command]));
      }
    } else if (submenus[name] case final held?) {
      held.add(command);
    } else {
      final held = [command];
      submenus[name] = held;
      layout.add((name, held));
    }
  }
  return [
    ...layout,
    for (final command in last) (null, [command]),
  ];
}

String _said(Command command) => [
  command.label,
  if (command.insecure) 'Potentially insecure',
  if (command.unavailable case final reason?) 'Unavailable: $reason',
].join('\n');

Widget _entry(
  BuildContext context,
  Command command, {
  required bool marked,
  required VoidCallback onPressed,
  FocusNode? focusNode,
}) {
  final theme = Theme.of(context);
  return MenuEntry(
    // The finder's destination carries a key of its own, so the way there can be followed.
    entryKey: marked ? const Key('highlighted') : ValueKey<String>(command.id),
    said: _said(command),
    focusNode: focusNode,
    overflowAxis: Axis.vertical,
    onPressed: command.available ? onPressed : null,
    trailingIcon: command.insecure ? const PotentiallyInsecureSign() : null,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: Sizes.menuEntry),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.tight),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              command.label,
              style: command.danger && command.available ? TextStyle(color: theme.colorScheme.error) : null,
            ),
            if (command.detail case final detail? when command.available)
              Text(detail, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            if (command.unavailable case final reason?)
              // Without a color of its own, so it is drawn as grey as the entry it explains.
              Text('Unavailable: $reason', style: TextStyle(fontSize: theme.textTheme.bodySmall?.fontSize)),
          ],
        ),
      ),
    ),
  );
}

Widget _submenu(
  BuildContext context,
  String name,
  List<Command> commands, {
  required MenuController controller,
  required List<Widget> entries,
  FocusNode? focusNode,
}) {
  // Still opened when nothing in it can run, so each reason can be read where the action is.
  final grey = !commands.any((command) => command.available);
  return SubmenuButton(
    key: Key('submenu $name'),
    controller: controller,
    focusNode: focusNode,
    style: grey ? SubmenuButton.styleFrom(foregroundColor: Theme.of(context).disabledColor) : null,
    menuChildren: entries,
    child: Semantics(button: true, hint: grey ? _allUnavailable : null, child: Text(name)),
  );
}
