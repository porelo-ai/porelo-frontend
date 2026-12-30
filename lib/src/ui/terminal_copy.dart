import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xterm/xterm.dart';

import '../app/session.dart';
import 'terminal_links.dart';
import 'tokens.dart';

/// The text of [range] as a person sees it on the screen: a cell nothing was written into reads as
/// the space it shows, up to the last cell written on its line.
///
/// xterm's own copy leaves such cells out, so what a program that moves the cursor rather than
/// writing a space - Claude Code does - showed as words came out as one.
String copiedText(Terminal terminal, BufferRange range) {
  final from = range.normalized;
  final out = StringBuffer();
  for (final segment in from.toSegments()) {
    if (segment.line < 0 || segment.line >= terminal.buffer.height) continue;
    final line = terminal.buffer.lines[segment.line];
    if (!(segment.line == from.begin.y || segment.line == 0 || line.isWrapped)) out.write('\n');
    final end = segment.end == null || segment.end! > line.length ? line.length : segment.end!;
    final text = StringBuffer();
    var written = 0;
    var i = segment.start ?? 0;
    while (i < end) {
      final codePoint = line.getCodePoint(i);
      final width = line.getWidth(i);
      if (codePoint == 0) {
        text.write(' ');
        i++;
        continue;
      }
      text.writeCharCode(codePoint);
      written = text.length;
      // The cell after a wide character belongs to it.
      i += width < 1 ? 1 : width;
    }
    out.write(text.toString().substring(0, written));
  }
  return out.toString();
}

/// Copying out of a terminal as it shows: its copy keys send this, and [CopiesAsShown] answers.
class CopyAsShownIntent extends Intent {
  /// The intent, which carries nothing.
  const CopyAsShownIntent();
}

/// The terminal's own keys, copying as shown and accepting desktop terminal paste keys.
Map<ShortcutActivator, Intent> get terminalShortcuts => <ShortcutActivator, Intent>{
  for (final entry in defaultTerminalShortcuts.entries)
    entry.key: entry.value is CopySelectionTextIntent ? const CopyAsShownIntent() : entry.value,
  if (defaultTargetPlatform == TargetPlatform.linux || defaultTargetPlatform == TargetPlatform.windows) ...{
    const SingleActivator(LogicalKeyboardKey.keyV, control: true, shift: true): const PasteTextIntent(
      SelectionChangedCause.keyboard,
    ),
    const SingleActivator(LogicalKeyboardKey.insert, shift: true): const PasteTextIntent(
      SelectionChangedCause.keyboard,
    ),
  },
};

/// What the mouse and the keys do in a terminal, in one line under it, with the links its program printed at the end.
///
/// **One line whatever it holds**: what does not fit is cut, and a task's terminal says all of it behind the *i*.
class TerminalPasteHint extends StatelessWidget {
  /// Creates the shared terminal hint.
  const TerminalPasteHint({super.key, this.ofTask = false, this.session});

  /// Whether this is a task's terminal: its tmux keeps the output and goes back in it, a Shift+drag selects in the
  /// window whatever the program asked of the mouse, and a plain drag goes to tmux, which selects past the screen's
  /// edge.
  final bool ofTask;

  /// The session whose links are offered at the line's end, or null where they stand elsewhere.
  final Session? session;

  @override
  Widget build(BuildContext context) {
    final mac = defaultTargetPlatform == TargetPlatform.macOS;
    final paste = mac ? 'Paste with ⌘V' : 'Paste with Ctrl+Shift+V';
    // Shift with it, since a task whose image has no binding of its own for PgUp hands that to the program.
    final back = 'Scroll back with the wheel or ${mac ? 'fn+Shift+↑' : 'Shift+PgUp'}';
    final words = ofTask ? '$back · Select with Shift+drag · $paste' : paste;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.small, vertical: Space.tight),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Flexible(child: Text(words, maxLines: 1, overflow: TextOverflow.ellipsis)),
                if (ofTask) ...<Widget>[
                  const SizedBox(width: Space.small),
                  Tooltip(
                    key: const Key('terminal-hints'),
                    triggerMode: TooltipTriggerMode.tap,
                    message:
                        '$back${mac ? ', on a keyboard with page keys Shift+PgUp' : ''}, '
                        'and forward with ${mac ? 'fn+Shift+↓' : 'Shift+PgDn'}.\n'
                        'Select what this screen shows with Shift+drag.\n'
                        'Drag without Shift to select in tmux, also past the screen’s edge.\n'
                        '$paste.',
                    child: const Icon(Icons.info_outline, size: Sizes.terminalText),
                  ),
                ],
              ],
            ),
          ),
          if (session case final session?) TerminalLinksButton(session: session),
        ],
      ),
    );
  }
}

/// Answers [CopyAsShownIntent] for the terminal under it, with what [controller] has selected.
class CopiesAsShown extends StatelessWidget {
  /// Constructor taking the terminal, its selection, and what is drawn.
  const CopiesAsShown({super.key, required this.terminal, required this.controller, required this.child});

  /// The terminal whose text is copied.
  final Terminal terminal;

  /// Its selection.
  final TerminalController controller;

  /// What is drawn, the terminal among it.
  final Widget child;

  @override
  Widget build(BuildContext context) => Actions(
    actions: <Type, Action<Intent>>{
      CopyAsShownIntent: CallbackAction<CopyAsShownIntent>(
        onInvoke: (_) {
          final selection = controller.selection;
          if (selection != null) Clipboard.setData(ClipboardData(text: copiedText(terminal, selection)));
          return null;
        },
      ),
    },
    child: child,
  );
}
