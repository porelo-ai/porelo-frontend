import 'package:material_ui/material_ui.dart';
import 'package:xterm/xterm.dart' hide Terminal;

import '../app/machines.dart';
import '../app/session.dart';
import 'session_terminal.dart';
import 'terminal_copy.dart';
import 'terminal_look.dart';
import 'tokens.dart';

/// A button that opens a terminal on a machine, for what only the person may type: a passphrase, a password, a code.
/// **It goes keyboard → terminal → ssh → the program there**; this window never holds it.
class TypedTerminal extends StatefulWidget {
  /// Constructor taking what is typed for ([task], which names the keys), where, and the command that asks for it.
  const TypedTerminal({
    required this.task,
    required this.machine,
    required this.command,
    required this.openWords,
    required this.onOver,
    this.onRuns,
    this.onRefused,
    this.enabled = true,
    this.opensItself = false,
    this.openTerminal,
    this.besideAgain,
    super.key,
  });

  /// What it is for, in one word.
  final String task;

  /// The machine, or null while it is not reached.
  final Machine? machine;

  /// The command that runs in it, asked when it opens.
  final List<String> Function() command;

  /// What the button says before the first time.
  final String openWords;

  /// Called once each time the command ended, with its exit code; what became true is asked of the machine, never read
  /// here.
  final ValueChanged<int?> onOver;

  /// Told whether its command runs, for a dialog that must not close meanwhile: closing would end the command.
  final ValueChanged<bool>? onRuns;

  /// Called with the reason where the terminal could not be started, so no command ran in it; null says it here alone.
  final ValueChanged<String>? onRefused;

  /// Whether it can be opened now.
  final bool enabled;

  /// Whether it opens as soon as it is shown, without a press.
  final bool opensItself;

  /// How a terminal is opened; null means a real pty.
  final OpenTerminal? openTerminal;

  /// What stands beside *Open it again* once the command ended, in place of how to paste; null for nothing.
  final Widget? besideAgain;

  @override
  State<TypedTerminal> createState() => _TypedTerminalState();
}

/// Why a dialog stays open while a [TypedTerminal] in it runs.
class TerminalHoldsOpen extends StatelessWidget {
  /// Constructor.
  const TerminalHoldsOpen({super.key});

  @override
  Widget build(BuildContext context) => const Text(
    'This stays open while the terminal runs, since closing it would cut off what runs on the machine. Finish it there, '
    'or end it with Ctrl+C.',
  );
}

class _TypedTerminalState extends State<TypedTerminal> {
  Session? _session;
  final _selection = TerminalController();

  @override
  void initState() {
    super.initState();
    if (widget.opensItself) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.enabled) _open();
      });
    }
  }

  void _open() {
    final machine = widget.machine;
    if (machine == null) return;
    final session = Session(
      task: widget.task,
      machine: machine,
      open: widget.openTerminal,
      run: widget.command(),
      // Only secrets are typed here, and some before the program there turned the echo off itself.
      echo: false,
    );
    var told = false;
    session.addListener(() {
      if (!mounted) return;
      setState(() {});
      if (session.state == SessionState.over && !told) {
        told = true;
        widget.onRuns?.call(false);
        widget.onOver(session.exitCode);
      }
    });
    // Opening it again replaces the one before, which is closed rather than left holding its terminal.
    final before = _session;
    setState(() => _session = session);
    before?.dispose();
    _selection.clearSelection();
    widget.onRuns?.call(session.state != SessionState.over);
    // Refused as it was made, before anybody could listen to it.
    if (session.problem case final why? when !session.started) widget.onRefused?.call(why);
  }

  @override
  void dispose() {
    _session?.dispose();
    _selection.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = _session;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (session == null || session.state == SessionState.over)
          Wrap(
            spacing: Space.small,
            runSpacing: Space.small,
            children: <Widget>[
              OutlinedButton.icon(
                key: Key('open-terminal ${widget.task}'),
                onPressed: widget.enabled && widget.machine != null ? _open : null,
                icon: const Icon(Icons.terminal, size: Sizes.rowIcon),
                label: Text(session == null ? widget.openWords : 'Open it again'),
              ),
              if (session != null) ?widget.besideAgain,
            ],
          ),
        if (session != null && !session.started)
          SelectableText(session.problem ?? '', style: TextStyle(color: Theme.of(context).colorScheme.error))
        else if (session != null) ...<Widget>[
          const SizedBox(height: Space.small),
          SizedBox(
            height: Sizes.terminal,
            child: ColoredBox(
              color: TerminalLook.background,
              child: CopiesAsShown(
                terminal: session.terminal,
                controller: _selection,
                child: SessionTerminal(
                  session: session,
                  viewKey: Key('typed-terminal ${widget.task}'),
                  controller: _selection,
                  theme: TerminalLook.theme,
                  // What is typed here is typed blind: the cursor at least says where it goes.
                  alwaysShowCursor: session.live,
                  padding: const EdgeInsets.all(Space.small),
                  textStyle: const TerminalStyle(fontSize: 12),
                ),
              ),
            ),
          ),
          if (widget.besideAgain == null || session.state != SessionState.over) const TerminalPasteHint(),
          TerminalCopyAsk(session: session),
        ],
      ],
    );
  }
}
