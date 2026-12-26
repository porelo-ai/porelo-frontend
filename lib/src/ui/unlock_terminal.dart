import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:xterm/xterm.dart';

import '../app/machines.dart';
import '../app/pty.dart' show TerminalStillRunning;
import '../app/run_porelo.dart' show asSentence;
import '../app/session.dart';
import 'dialog_scroll.dart';

import 'package:guided_walk/guided_walk.dart';

import 'session_terminal.dart';
import 'tokens.dart';
import 'terminal_copy.dart';
import 'terminal_links.dart';
import 'terminal_look.dart';

/// Opens [machine]'s vault by its passphrase, typed into a terminal running [command] there, or fed by it from the
/// secrets file where [explanation] says so.
///
/// The only way from here to a vault nothing has opened yet: unlocking with a device needs the
/// device enrolled, and enrolling needs the vault open. Returns once the dialog is put away.
Future<void> unlockInATerminal(
  BuildContext context, {
  required Machine machine,
  required List<String> command,
  OpenTerminal? open,
  String? explanation,
}) => runInATerminal(
  context,
  title: 'Open the vault on ${machine.name}',
  explanation:
      explanation ??
      "Type the vault's passphrase into the terminal. It goes straight to the machine "
          'and never through this program, and nothing here keeps it.',
  machine: machine,
  command: command,
  open: open,
);

/// What a terminal's program did, as far as this side saw it: whether it was started, and its exit code, also one
/// that arrived while the terminal closed; no code when none was seen.
typedef TerminalEnd = ({bool started, int? code});

/// What a terminal says while its program prints nothing, unless the caller says more.
const stillRunningWords = 'Still running on the machine. It may print nothing for a while.';

/// The terminal's button that stops its program, unless the caller names it otherwise.
const cancelItWords = 'Cancel it';

/// Runs [command] on [machine] in a terminal a person types into, for a value this program must
/// never hold. Returns once the dialog is put away, with what its program did; what came of it is
/// asked of the machine then.
/// [onExit] reports a process exit, never cancellation; [completed] is shown only after exit zero.
/// [showCommand] hides the line behind Details when false.
/// [shownCommand] can show a readable command when the actual argument list uses a shell parameter.
/// Without [echo], nothing typed is drawn from the terminal's start on: for a program that asks for a secret.
/// With [waitsOnItsProgram], a program that outlives the close is thrown as a [TerminalStillRunning],
/// for a caller that counts it as running until it ended; any other caller is not told of it.
Future<TerminalEnd> runInATerminal(
  BuildContext context, {
  required String title,
  required String explanation,
  required Machine machine,
  required List<String> command,
  OpenTerminal? open,
  bool echo = true,
  bool forwardsALoginReply = false,
  String stillWorking = stillRunningWords,
  String cancel = cancelItWords,
  Future<String?> Function()? whatCameOfIt,
  ValueChanged<int>? onExit,
  String? shownCommand,
  bool showCommand = true,
  String? completed,
  Future<bool> Function(int code)? finish,
  Future<void> Function()? afterClose,
  ValueChanged<String>? lastLine,
  ValueChanged<String>? shown,
  bool waitsOnItsProgram = false,
  bool answersForTheWindow = false,
  ValueChanged<String?>? jsonAnswer,
  List<String> jsonHolding = const [],
  String? typedIn,
  bool pasteHint = true,
  bool cancelAsks = true,
  bool clears = false,
  Key? key,
}) async {
  final closed = Completer<TerminalEnd>();
  // Handled from the start: its program outliving the close would otherwise be an error nobody handles.
  unawaited(closed.future.then<void>((_) {}, onError: (Object _) {}));
  var built = false;
  // Not waited on: a navigator that goes away with the terminal open never returns from the dialog, so the end comes
  // from the terminal's own going away, and whatever its caller holds for it is let go of then too.
  final dialog = showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => _UnlockTerminal(
      key: key,
      title: title,
      explanation: explanation,
      machine: machine,
      command: command,
      open: open,
      echo: echo,
      forwardsALoginReply: forwardsALoginReply,
      stillWorking: stillWorking,
      cancel: cancel,
      whatCameOfIt: whatCameOfIt,
      onExit: onExit,
      shownCommand: shownCommand,
      showCommand: showCommand,
      completed: completed,
      finish: finish,
      afterClose: afterClose,
      lastLine: lastLine,
      shown: shown,
      answersForTheWindow: answersForTheWindow,
      jsonAnswer: jsonAnswer,
      jsonHolding: jsonHolding,
      typedIn: typedIn,
      pasteHint: pasteHint,
      cancelAsks: cancelAsks,
      clears: clears,
      built: () => built = true,
      closing: (leaving) => leaving.then(closed.complete, onError: closed.completeError),
    ),
  );
  unawaited(
    dialog.then<void>(
      (_) {
        // Put away before it was ever built: nothing was started, and no terminal will say so.
        if (!built && !closed.isCompleted) closed.complete((started: false, code: null));
      },
      onError: (Object _) {
        if (!built && !closed.isCompleted) closed.complete((started: false, code: null));
      },
    ),
  );
  try {
    return await closed.future;
  } on TerminalStillRunning {
    if (waitsOnItsProgram) rethrow;
    return (started: true, code: null);
  }
}

/// The last JSON object [terminal] shows, joined over the rows it wrapped over, or null where it shows none: a
/// program's answer for this one, also where a line of words followed it.
///
/// It is the last object that holds every field in [holding], so one printed after it is never taken for it; one larger
/// than [most] characters is never decoded.
String? readJsonAnswer(Terminal terminal, {List<String> holding = const [], int most = 256 * 1024}) {
  final lines = terminal.buffer.lines;
  var row = lines.length - 1;
  while (row >= 0) {
    var first = row;
    while (first > 0 && lines[first].isWrapped) {
      first--;
    }
    final rows = [for (var each = first; each <= row; each++) lines[each].getText()];
    final size = rows.fold<int>(0, (sum, each) => sum + each.length);
    final text = size > most ? '' : rows.join().trim();
    if (text.startsWith('{') && text.length <= most) {
      try {
        if (jsonDecode(text) case final Map<String, dynamic> object when holding.every(object.containsKey)) return text;
      } on FormatException {
        // Words that look like an object: the answer, if any, stands above.
      }
    }
    row = first - 1;
  }
  return null;
}

/// Takes the last thing [terminal] shows off its screen if it is a JSON object, however many rows it wrapped over: an
/// answer for the program, not the person. Anything else stays, for it may be all a failure said.
///
/// With [refusal] only an object with words for a person goes, and those words are answered; null where nothing went.
@visibleForTesting
String? eraseJsonAnswer(Terminal terminal, {bool refusal = false}) {
  final lines = terminal.buffer.lines;
  var last = lines.length - 1;
  while (last >= 0 && lines[last].getText().trim().isEmpty) {
    last--;
  }
  if (last < 0) return null;
  var first = last;
  while (first > 0 && lines[first].isWrapped) {
    first--;
  }
  final text = [for (var row = first; row <= last; row++) lines[row].getText()].join().trim();
  final String? words;
  try {
    final answer = jsonDecode(text);
    if (answer is! Map) return null;
    final said = answer['words'];
    words = said is String && said.trim().isNotEmpty ? said.trim() : null;
  } on FormatException {
    return null;
  }
  if (refusal && words == null) return null;
  // The cursor cannot climb above the screen, so rows that scrolled past its top are blanked where they stand.
  for (var row = first; row < terminal.buffer.scrollBack && row <= last; row++) {
    lines[row]
      ..eraseRange(0, lines[row].length, terminal.cursor)
      ..isWrapped = false;
  }
  final up = terminal.buffer.absoluteCursorY - first;
  terminal.write('\r${up > 0 ? '\x1b[${up}A' : ''}\x1b[J');
  return words;
}

/// Overwrites every cell [terminal] holds, scrolled back or not, and lets the lines go: what it showed is read by
/// nobody after it. A copy the system made of its memory is out of this program's reach.
void overwriteTerminal(Terminal terminal) {
  for (final buffer in [terminal.mainBuffer, terminal.altBuffer]) {
    buffer.lines.forEach((line) => line.data.fillRange(0, line.data.length, 0));
    buffer.clear();
  }
  // Draws the emptied screen, with the cursor at its top.
  terminal.write('\x1b[2J\x1b[H');
}

class _UnlockTerminal extends StatefulWidget {
  const _UnlockTerminal({
    required this.title,
    required this.explanation,
    required this.machine,
    required this.command,
    this.open,
    this.echo = true,
    this.forwardsALoginReply = false,
    required this.stillWorking,
    required this.cancel,
    this.whatCameOfIt,
    this.onExit,
    this.shownCommand,
    this.showCommand = true,
    this.completed,
    this.finish,
    this.afterClose,
    this.lastLine,
    this.shown,
    this.answersForTheWindow = false,
    this.jsonAnswer,
    this.jsonHolding = const [],
    this.typedIn,
    this.pasteHint = true,
    this.cancelAsks = true,
    this.clears = false,
    required this.built,
    required this.closing,
    super.key,
  });

  final String title;
  final String explanation;
  final Machine machine;
  final List<String> command;
  final OpenTerminal? open;
  final bool echo;
  final bool forwardsALoginReply;

  /// What is said while it runs: a terminal that prints nothing for minutes looks finished.
  final String stillWorking;

  /// The button that ends it early, which is never the obvious one while it runs.
  final String cancel;

  /// Asked of the machine once the terminal has ended, and said in one sentence of the interface's
  /// own: at the end two programs speak at once in the terminal, and neither is the verdict.
  final Future<String?> Function()? whatCameOfIt;

  final ValueChanged<int>? onExit;
  final String? shownCommand;
  final bool showCommand;
  final String? completed;
  final Future<bool> Function(int code)? finish;
  final Future<void> Function()? afterClose;

  /// Told the terminal's last line with text when its command ends, before [finish]: what a failed command said last.
  final ValueChanged<String>? lastLine;

  /// Told all the terminal shows when its command ends, beside [lastLine]: where a refusal's name stands above a line
  /// that follows it.
  final ValueChanged<String>? shown;

  /// Its command ends on a JSON answer meant for this program, taken off the screen once read; a refusal's own words are
  /// then said below it.
  final bool answersForTheWindow;

  /// Told the last JSON object the terminal shows when its command ends, whatever its code, or null.
  final ValueChanged<String?>? jsonAnswer;

  /// The fields [jsonAnswer]'s object holds; another object is not its answer.
  final List<String> jsonHolding;

  /// Typed into the terminal once its program first printed, as a shell's prompt, and never followed by Enter: a
  /// command the person reads and runs themselves.
  final String? typedIn;

  /// Whether the way to paste is said; not where nothing is typed in.
  final bool pasteHint;

  /// Whether ending it early asks first.
  final bool cancelAsks;

  /// Overwrites all the terminal held once its program ended or it is put away, after what it answered was read: for a
  /// program that shows a secret. What a refusal said last is then said below it.
  final bool clears;
  final ValueChanged<Future<TerminalEnd>> closing;

  /// Told once the terminal is made, so a dialog put away before that ends with nothing started.
  final VoidCallback built;

  @override
  State<_UnlockTerminal> createState() => _UnlockTerminalState();
}

class _UnlockTerminalState extends State<_UnlockTerminal> {
  late final Session _session = Session(
    task: 'vault',
    machine: widget.machine,
    open: widget.open,
    run: widget.command,
    echo: widget.echo,
    forwardsALoginReply: widget.forwardsALoginReply,
  )..addListener(_changed);

  // Asked for once the dialog is on screen: an autofocus inside a dialog loses to its buttons.
  final _keyboard = FocusNode(debugLabel: 'terminal in a dialog');
  final _selection = TerminalController();

  @override
  void initState() {
    super.initState();
    widget.built();
    if (widget.typedIn != null) _session.terminal.addListener(_typeIn);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _keyboard.requestFocus();
    });
  }

  bool _typed = false;

  /// Types [_UnlockTerminal.typedIn] once the program first printed, so a shell's start does not swallow or echo it
  /// twice; without a line end, so it is never run.
  void _typeIn() {
    final text = widget.typedIn;
    if (_typed || text == null || !_session.live) return;
    // The listener stays until dispose: xterm's terminal cannot lose one while it tells them.
    _typed = true;
    _session.type(text.replaceAll(RegExp(r'[\r\n]'), ''));
  }

  /// Ends it early, once the person says so.
  Future<void> _cancelIt() async {
    if (!widget.cancelAsks) return Navigator.of(context).pop();
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${widget.cancel}?'),
        content: const Text('It is still running. Ending it now loses what it has done so far.'),
        actions: <Widget>[
          TextButton(
            key: const Key('unlock-cancel-no'),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Let it run'),
          ),
          FilledButton(
            key: const Key('unlock-cancel-yes'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(widget.cancel),
          ),
        ],
      ),
    );
    if (yes == true && mounted) Navigator.of(context).pop();
  }

  /// What the machine says came of it, once asked; null before.
  String? _cameOfIt;
  bool _asked = false;
  bool _reportedExit = false;
  bool _finishing = false;
  late bool _showCommand = widget.showCommand;

  void _changed() {
    if (!mounted) return;
    setState(() {});
    final code = _session.exitCode;
    if (!_reportedExit && code != null) {
      _reportedExit = true;
      widget.onExit?.call(code);
      _tellLastLine();
      widget.jsonAnswer?.call(readJsonAnswer(_session.terminal, holding: widget.jsonHolding));
      if (widget.answersForTheWindow) {
        final words = eraseJsonAnswer(_session.terminal, refusal: code != 0);
        if (code != 0) _cameOfIt = words == null ? null : asSentence(words);
      }
      if (widget.clears) {
        // The program's own refusal only: ended from outside, its last line may be what was typed or shown.
        if (const {64, 65, 69}.contains(code)) _cameOfIt = _lastLine();
        overwriteTerminal(_session.terminal);
      }
      if (widget.finish case final finish?) {
        _finishing = true;
        unawaited(() async {
          try {
            final verified = await finish(code);
            if (mounted && verified) _closeOwnRoute();
          } on Exception {
            if (mounted) setState(() => _cameOfIt = 'The terminal check could not complete.');
          } finally {
            if (mounted) setState(() => _finishing = false);
          }
        }());
      }
    }
    final asking = widget.whatCameOfIt;
    if (asking != null && !_asked && _session.state == SessionState.over) {
      _asked = true;
      unawaited(
        asking().then((said) {
          if (mounted) setState(() => _cameOfIt = said);
        }),
      );
    }
  }

  /// Tells [_UnlockTerminal.lastLine] the terminal's last line with text.
  void _tellLastLine() {
    final told = widget.lastLine;
    if (told == null && widget.shown == null) return;
    final term = _session.terminal;
    final shown = copiedText(
      term,
      BufferRangeLine(CellOffset(0, 0), CellOffset(term.viewWidth - 1, term.buffer.height - 1)),
    );
    widget.shown?.call(shown);
    told?.call(_lastLine());
  }

  /// The terminal's last line with text, or an empty one.
  String _lastLine() {
    final term = _session.terminal;
    return copiedText(
      term,
      BufferRangeLine(CellOffset(0, 0), CellOffset(term.viewWidth - 1, term.buffer.height - 1)),
    ).split('\n').map((line) => line.trimRight()).lastWhere((line) => line.isNotEmpty, orElse: () => '');
  }

  /// Closes this terminal's dialog, together with a cancel confirmation still open above it.
  void _closeOwnRoute() {
    final route = ModalRoute.of(context);
    if (route == null || !route.isActive) return;
    final navigator = Navigator.of(context);
    if (!route.isCurrent) navigator.popUntil((each) => each == route);
    navigator.pop();
  }

  @override
  void dispose() {
    final started = _session.started;
    // Also where the close failed: nothing more is read into the terminal by then, and the code stays in it otherwise.
    var cleared = !widget.clears;
    void clear() {
      if (!cleared) overwriteTerminal(_session.terminal);
      cleared = true;
    }

    widget.closing(
      _session
          .leave()
          .then((_) async {
            // A program that ended while its terminal closed may still have done its work: what it did is said on.
            final code = _session.exitCode;
            if (!_reportedExit && code != null) {
              _reportedExit = true;
              widget.onExit?.call(code);
              _tellLastLine();
              // Its answer too: a program that ended as its terminal closed may have done all its work.
              widget.jsonAnswer?.call(readJsonAnswer(_session.terminal, holding: widget.jsonHolding));
            }
            clear();
            await widget.afterClose?.call();
            return (started: started, code: code);
          })
          .whenComplete(clear),
    );
    if (widget.typedIn != null) _session.terminal.removeListener(_typeIn);
    _session
      ..removeListener(_changed)
      ..dispose();
    _keyboard.dispose();
    _selection.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: SizedBox(
      width: Sizes.dialog,
      child: DialogScroll(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(widget.explanation, key: const Key('unlock-explained')),
            const SizedBox(height: Space.small),
            if (!widget.showCommand)
              TextButton(
                onPressed: () => setState(() => _showCommand = !_showCommand),
                child: Text(_showCommand ? 'Hide details' : 'Details'),
              ),
            if (_showCommand)
              SelectableText(
                widget.shownCommand ?? widget.command.join(' '),
                key: const Key('unlock-command'),
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              ),
            const SizedBox(height: Space.small),
            SizedBox(
              height: Sizes.terminal,
              child: ColoredBox(
                color: TerminalLook.background,
                child: WalkSecret(
                  child: CopiesAsShown(
                    terminal: _session.terminal,
                    controller: _selection,
                    child: SessionTerminal(
                      session: _session,
                      viewKey: const Key('unlock-terminal'),
                      theme: TerminalLook.theme,
                      controller: _selection,
                      focusNode: _keyboard,
                      // The cursor always shown while it waits: a pasted sign-in code went in with
                      // nothing to say where (on a rented machine). What runs here may hide
                      // its own; this terminal is for one answer typed by a person.
                      alwaysShowCursor: _session.live,
                      padding: const EdgeInsets.all(Space.small),
                      textStyle: const TerminalStyle(fontSize: 12),
                    ),
                  ),
                ),
              ),
            ),
            if (widget.pasteHint) const TerminalPasteHint(),
            TerminalCopyAsk(session: _session),
            // A link left on offer after it ended invites doing it all again.
            if (_session.state != SessionState.over) TerminalLinks(session: _session),
            if (_session.state != SessionState.over) ...<Widget>[
              const SizedBox(height: Space.small),
              Text(widget.stillWorking, key: const Key('unlock-working')),
            ],
            if (_session.state == SessionState.over) ...<Widget>[
              const SizedBox(height: Space.small),
              Text(
                _cameOfIt ??
                    (_session.exitCode == Session.refusedCode
                        ? 'The machine refused this. What it said is above.'
                        : _session.problem) ??
                    (widget.completed != null && _session.exitCode == 0 ? widget.completed : null) ??
                    (widget.whatCameOfIt == null
                        ? 'The terminal has ended. What came of it is asked of the machine when this is '
                              'put away.'
                        : 'The terminal has ended. Asking the machine what came of it…'),
                key: const Key('unlock-ended'),
                style: _cameOfIt == null ? null : Theme.of(context).textTheme.titleSmall,
              ),
            ],
          ],
        ),
      ),
    ),
    // Done once it has ended; before that only ending it early, asked first, and never the
    // filled button: a sign-in nearly ended by a press while its image was building.
    actions: <Widget>[
      if (_session.state == SessionState.over)
        FilledButton(
          key: const Key('unlock-done'),
          onPressed: _finishing ? null : () => Navigator.of(context).pop(),
          child: const Text('Done'),
        )
      else
        TextButton(key: const Key('unlock-cancel'), onPressed: _cancelIt, child: Text(widget.cancel)),
    ],
  );
}
