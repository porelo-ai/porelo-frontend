import 'dart:async';

import 'package:flutter/rendering.dart' show RenderAbstractViewport, SelectedContent;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/earlier_output.dart';
import '../app/session.dart' show copyToClipboard;
import '../app/shown_text.dart';
import 'terminal_look.dart';
import 'tokens.dart';
import 'trackpad_as_wheel.dart';

/// A terminal session's earlier output, read only, in the live terminal's place, newest line at the bottom.
///
/// **Never the terminal's own buffer**: these lines are a list of their own, so nothing the person is reading moves
/// when output arrives or older lines come in. **What ends the list is said**: its top says nothing older is kept only where
/// the daemon said so; a recording that is not kept, a refusal and a full list are each
/// said in their own words.
class EarlierOutputPane extends StatefulWidget {
  /// Constructor taking what is shown and what closes it.
  const EarlierOutputPane({
    required this.earlier,
    required this.focusNode,
    required this.onClose,
    this.onKey,
    super.key,
  });

  /// The earlier output of the session.
  final EarlierOutput earlier;

  /// The keyboard while it is shown.
  final FocusNode focusNode;

  /// Goes back to the terminal.
  final VoidCallback onClose;

  /// Sees a key it does not take itself, as the terminal's would.
  final FocusOnKeyEventCallback? onKey;

  @override
  State<EarlierOutputPane> createState() => _EarlierOutputPaneState();
}

class _EarlierOutputPaneState extends State<EarlierOutputPane> {
  /// Where it stands: 0 at its newest line, more the older.
  final _scroll = ScrollController();

  /// What selects in the lines, another one for each recording.
  var _area = GlobalKey<SelectionAreaState>();

  /// What is selected, for the copy keys.
  String? _selected;

  /// The lines built, by their index in the list, so that a copied one can tell whether another follows.
  final _copied = <int, _CopiedDelegate>{};

  /// The recording last shown: another one's lines start at their newest, with nothing selected.
  String? _of;

  /// Selecting never takes the keyboard from the pane's own node, which answers its keys.
  final FocusNode _selectionFocus = FocusNode(canRequestFocus: false, skipTraversal: true);

  @override
  void dispose() {
    _selectionFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _askForMore();
  }

  double? _textSize;

  /// The line held in the middle of the view while the lines take another size, and how far down it that point is; null
  /// once they stand. A further size meanwhile holds the same one, since the lines have not been laid out yet.
  _Held? _held;

  /// Another size of the text moves every line: the one in the middle of the view is brought back there.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final size = TerminalTextSize.of(context);
    final before = _textSize;
    _textSize = size;
    if (before == null || before == size) return;
    // Flutter measures a selection before the lines have their new layout, and fails on one scrolled away.
    // A blank line selected has no text, so whether there is one is not asked.
    _area.currentState?.selectableRegion.clearSelection();
    if (!_scroll.hasClients) return;
    // At the newest line it stays there, as the terminal does at its end.
    if (_held == null && _scroll.position.pixels <= _scroll.position.minScrollExtent) return;
    if (_held ?? _middle() case final held?) _hold(_Held(held.index, held.part));
  }

  _Held? _middle() {
    final middle = _scroll.position.viewportDimension / 2;
    for (final MapEntry(key: index, value: line) in _copied.entries) {
      if (line.place case (final top, final height)? when top <= middle && top + height > middle) {
        return _Held(index, (middle - top) / height);
      }
    }
    return null;
  }

  /// Scrolls [held] back to the middle of the view once the lines are laid out in their new size. A line that broke
  /// anew may stand past what is built: the view then goes towards it first, at most [tries] times.
  void _hold(_Held held, {int tries = 4}) {
    _held = held;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // A newer size holds the line now.
      if (!mounted || !identical(_held, held)) return;
      if (!_scroll.hasClients || _copied.isEmpty) return _held = null;
      final at = _scroll.position;
      void to(double pixels) => at.jumpTo(pixels.clamp(at.minScrollExtent, at.maxScrollExtent));
      if (_copied[held.index]?.place case (final top, final height)?) {
        to(at.pixels + at.viewportDimension / 2 - (top + held.part * height));
        // The lines stand where the view went only after the next frame.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (identical(_held, held)) _held = null;
        });
      } else if (tries > 0) {
        to(at.pixels + (held.index > _copied.keys.first ? 1 : -1) * at.viewportDimension);
        _hold(held, tries: tries - 1);
      } else {
        _held = null;
      }
      WidgetsBinding.instance.scheduleFrame();
    });
  }

  @override
  void didUpdateWidget(EarlierOutputPane old) {
    super.didUpdateWidget(old);
    if (old.earlier != widget.earlier) _askForMore();
  }

  /// Escape goes back to the terminal, a page key turns a page, and Ctrl+C, with Shift or without, copies what is
  /// selected.
  KeyEventResult _key(FocusNode node, KeyEvent event) {
    final passed = widget.onKey?.call(node, event) ?? KeyEventResult.ignored;
    if (passed != KeyEventResult.ignored || event is KeyUpEvent) return passed;
    final keys = HardwareKeyboard.instance;
    if (keys.isAltPressed || keys.isMetaPressed) return passed;
    if (keys.isControlPressed) {
      final selected = _selected ?? '';
      if (event.logicalKey != LogicalKeyboardKey.keyC || selected.isEmpty) return passed;
      if (event is KeyDownEvent) unawaited(copyToClipboard(selected));
      return KeyEventResult.handled;
    }
    switch (event.logicalKey) {
      case LogicalKeyboardKey.escape:
        widget.onClose();
      case LogicalKeyboardKey.pageUp:
        _turn(1);
      case LogicalKeyboardKey.pageDown:
        _turn(-1);
      default:
        return passed;
    }
    return KeyEventResult.handled;
  }

  /// Turns [pages] towards the oldest line.
  void _turn(int pages) {
    if (!_scroll.hasClients) return;
    final at = _scroll.position;
    at.jumpTo((at.pixels + pages * at.viewportDimension * 0.9).clamp(at.minScrollExtent, at.maxScrollExtent));
  }

  void _askForMore() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) widget.earlier.more();
  });

  @override
  Widget build(BuildContext context) {
    const console = TerminalLook.screen;
    final text = TerminalLook.text(size: TerminalTextSize.of(context));
    final small = Theme.of(context).textTheme.bodySmall?.copyWith(color: console.muted);
    return Focus(
      focusNode: widget.focusNode,
      onKeyEvent: _key,
      child: ColoredBox(
        color: TerminalLook.screen.background,
        child: ListenableBuilder(
          listenable: widget.earlier,
          builder: (context, _) {
            final lines = widget.earlier.lines;
            if (_of != widget.earlier.of) {
              _of = widget.earlier.of;
              _area = GlobalKey<SelectionAreaState>();
              _selected = null;
            }
            // Between the terminal's own lines and the recording's older ones.
            final divider = widget.earlier.mayOverlap && lines.length > widget.earlier.ofTheTerminal
                ? widget.earlier.ofTheTerminal
                : null;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Space.normal),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          'Earlier output, read only: ${lines.length} ${lines.length == 1 ? 'line' : 'lines'}',
                          key: const Key('earlier-title'),
                          style: small?.copyWith(color: console.strong, fontWeight: FontWeight.w600),
                        ),
                      ),
                      TextButton.icon(
                        key: const Key('earlier-close'),
                        style: TextButton.styleFrom(foregroundColor: console.strong),
                        onPressed: widget.onClose,
                        icon: const Icon(Icons.arrow_back, size: Sizes.terminalText),
                        label: const Text('Back to the terminal'),
                      ),
                    ],
                  ),
                ),
                if (widget.earlier.replaced)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.normal, vertical: Space.small),
                    child: Text(
                      'This session’s recording was begun anew, as by a new start. Its new output is shown from its end.',
                      key: const Key('earlier-replaced'),
                      style: small,
                    ),
                  ),
                Expanded(
                  child: Listener(
                    onPointerDown: (_) => widget.focusNode.requestFocus(),
                    child: TrackpadAsWheel(
                      child: SelectionArea(
                        key: _area,
                        focusNode: _selectionFocus,
                        onSelectionChanged: (content) => _selected = content?.plainText,
                        // The newest line is index 0 at the bottom: older lines come in at the top and move nothing.
                        child: ListView.builder(
                          key: const Key('earlier-list'),
                          controller: _scroll,
                          reverse: true,
                          padding: const EdgeInsets.symmetric(horizontal: Sizes.terminalSide, vertical: Space.normal),
                          itemCount: lines.length + 1 + (divider == null ? 0 : 1),
                          itemBuilder: (context, index) {
                            if (index == divider) return _Copied(index: index, of: _copied, child: _divider(small));
                            final at = divider != null && index > divider ? index - 1 : index;
                            if (at == lines.length) {
                              return _Copied(index: index, of: _copied, child: _top(context, small));
                            }
                            final line = shownLine(lines[lines.length - 1 - at]);
                            // A rule drawn at another width is cut at this one's, never broken onto a second line.
                            final rule = _rule.hasMatch(line);
                            return _Copied(
                              index: index,
                              of: _copied,
                              blank: line.isEmpty,
                              child: Text(
                                // Nothing can be selected in an empty text, and its line would be missing in a copy.
                                line.isEmpty ? ' ' : line,
                                style: text,
                                softWrap: !rule,
                                overflow: rule ? TextOverflow.clip : null,
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// A line of nothing but box-drawing characters and blanks.
  static final _rule = RegExp(r'^[\u2500-\u257F\s]+$');

  /// Between the recording's lines and the terminal's own, where not all of the terminal's matched the recording.
  Widget _divider(TextStyle? style) => Padding(
    padding: const EdgeInsets.symmetric(vertical: Space.small),
    child: Text(
      widget.earlier.matched == 0
          ? 'Older lines, from Porelo’s recording. They may repeat lines below.'
          : 'Older lines, from Porelo’s recording. They may repeat lines below: only ${widget.earlier.matched} of those '
                'matched.',
      key: const Key('earlier-overlap'),
      style: style,
    ),
  );

  /// What stands above the oldest line held: a request out, how it ended, or an ask for more.
  Widget _top(BuildContext context, TextStyle? style) {
    final earlier = widget.earlier;
    if (earlier.end == EarlierEnd.more) {
      // Reaching this far up is the person's ask for the page beyond it.
      _askForMore();
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.small),
        child: Text('Loading earlier output…', key: const Key('earlier-status'), style: style),
      );
    }
    final (words, retry) = switch (earlier.end) {
      EarlierEnd.more => ('', false),
      EarlierEnd.start => ('Nothing older is kept.', false),
      EarlierEnd.notKept => (
        earlier.lines.isEmpty ? 'This session’s earlier output is not kept.' : 'Nothing older than this is kept.',
        false,
      ),
      EarlierEnd.byTheProgram => (
        earlier.live
            ? 'The agent keeps its older output itself. Go back to the terminal and turn the wheel there to scroll to it.'
            : 'Older output cannot be shown: the agent kept it itself, and its session has ended.',
        false,
      ),
      EarlierEnd.failed => ('Earlier output could not be read. ${earlier.problem ?? ''}', true),
      EarlierEnd.full => (
        'Showing the latest ${EarlierOutput.mostLines} earlier lines; older ones are not loaded, and this is not the '
            'session’s start.',
        false,
      ),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.small),
      child: Wrap(
        spacing: Space.normal,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          Text(words, key: const Key('earlier-status'), style: style),
          if (retry)
            TextButton(
              key: const Key('earlier-retry'),
              style: TextButton.styleFrom(foregroundColor: TerminalLook.screen.strong),
              onPressed: () {
                // The button goes with the failure, and the pane's keys must not go with it.
                widget.focusNode.requestFocus();
                unawaited(earlier.retry());
              },
              child: const Text('Try again'),
            ),
        ],
      ),
    );
  }
}

/// The point [part] of the way down the line [index], held in the middle of the view for one change of the size.
class _Held {
  _Held(this.index, this.part);

  final int index;
  final double part;
}

/// The line [child] as it is copied: Flutter joins what is selected in several texts without any line end, so each line
/// adds its own where the one below it is selected too.
class _Copied extends StatefulWidget {
  const _Copied({required this.index, required this.of, required this.child, this.blank = false});

  /// Its place in the list, 0 the lowest.
  final int index;

  /// All lines built, by their index.
  final Map<int, _CopiedDelegate> of;

  /// Whether the line is empty, whatever stands in for it.
  final bool blank;

  final Widget child;

  @override
  State<_Copied> createState() => _CopiedState();
}

class _CopiedState extends State<_Copied> {
  late final _delegate = _CopiedDelegate(() => widget, () => context);

  @override
  void initState() {
    super.initState();
    widget.of[widget.index] = _delegate;
    // The list hears of a line in a container of its own only one frame later, and nothing else may draw one.
    WidgetsBinding.instance.addPostFrameCallback((_) => WidgetsBinding.instance.scheduleFrame());
  }

  @override
  void didUpdateWidget(_Copied old) {
    super.didUpdateWidget(old);
    _forget(old);
    widget.of[widget.index] = _delegate;
  }

  @override
  void dispose() {
    _forget(widget);
    _delegate.dispose();
    super.dispose();
  }

  /// Another line may stand at that index by now.
  void _forget(_Copied old) {
    if (old.of[old.index] == _delegate) old.of.remove(old.index);
  }

  @override
  Widget build(BuildContext context) => SelectionContainer(delegate: _delegate, child: widget.child);
}

class _CopiedDelegate extends StaticSelectionContainerDelegate {
  _CopiedDelegate(this._line, this._context);

  final _Copied Function() _line;
  final BuildContext Function() _context;

  /// Where the line stands in the list's view, from its top, and how high it is, as last laid out; null for one the
  /// list keeps without showing it, as it does a selected line scrolled away.
  (double top, double height)? get place {
    final box = _context().findRenderObject() as RenderBox?;
    if (box == null || !box.attached || !box.hasSize || box.size.isEmpty) return null;
    final top = box.localToGlobal(Offset.zero, ancestor: RenderAbstractViewport.of(box)).dy;
    return top.isFinite ? (top, box.size.height) : null;
  }

  bool get _selected => super.getSelectedContent() != null;

  @override
  SelectedContent? getSelectedContent() {
    final text = super.getSelectedContent()?.plainText;
    if (text == null) return null;
    final line = _line();
    final follows = line.of[line.index - 1]?._selected ?? false;
    return SelectedContent(plainText: '${line.blank ? '' : text}${follows ? '\n' : ''}');
  }
}

/// [line] as the pane draws it: every character drawn as nothing or that turns the order of text around written out,
/// as the rest of the window writes out text from outside; a tab stays, since it is layout. A line is cut where it is
/// stored ([cutLine]).
String shownLine(String line) => writtenOut(line, keep: {0x09});
