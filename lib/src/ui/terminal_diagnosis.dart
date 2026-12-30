import 'dart:async';
import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:xterm/xterm.dart';

import '../app/terminal_diagnosis_io.dart';
import '../app/this_computer.dart';
import '../app/wsl.dart';
import 'tokens.dart';
import 'terminal_look.dart';
import '../wire/limit_factors.dart';

/// Sends [bytes] into a WSL distribution and answers what `od -c` read there.
typedef ThroughWsl = Future<String> Function(String distribution, List<int> bytes, {required bool pseudoconsole});

/// `porelo_frontend --diagnose-terminal`: the terminal widget the app uses, with every event that
/// reaches it shown and logged, and the bytes it would send carried through `wsl.exe` as the attach
/// carries them.
///
/// **For finding out what Windows delivers**, not for work: it starts no task and changes nothing.
/// Each key event (its logical and physical key and its character), each wheel event, and each
/// byte string the terminal would send is listed, and written to `porelo-terminal-diagnose.txt` in
/// the system's temporary folder (`%TEMP%` on Windows) for the person to send back.
///
/// Two switches answer the two questions: which input path the widget uses (the text-input path,
/// as on Linux, or the key events alone), and whether what was typed survives `wsl.exe`, through
/// pipes as the relay uses them or through a pseudoconsole as the attach does.
class TerminalDiagnosis extends StatefulWidget {
  /// Constructor taking, for a test, how WSL is asked, how bytes are sent through it, and the log.
  const TerminalDiagnosis({this.wsl, this.throughWsl, this.log, super.key});

  /// How the distributions are listed; null for `wsl.exe` itself.
  final Wsl? wsl;

  /// How bytes are sent into a distribution; null for the real way.
  final ThroughWsl? throughWsl;

  /// Where the lines are written; null for `porelo-terminal-diagnose.txt` in the temporary folder.
  final DiagnosisLog? log;

  @override
  State<TerminalDiagnosis> createState() => _TerminalDiagnosisState();
}

class _TerminalDiagnosisState extends State<TerminalDiagnosis> {
  final Terminal _terminal = Terminal(maxLines: 1000);
  final FocusNode _focus = FocusNode();
  final List<String> _lines = <String>[];
  final List<int> _sent = <int>[];
  late final DiagnosisLog _log = widget.log ?? DiagnosisLog.inTemporaryFolder();
  List<String> _distributions = const <String>[];
  String? _distribution;
  bool _keyEventsOnly = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _terminal.onOutput = (data) {
      _sent.addAll(utf8.encode(data));
      _say('terminal would send ${_shown(data)}');
    };
    _terminal.write('Type here, turn the wheel over this pane, then send what was typed into WSL.\r\n');
    HardwareKeyboard.instance.addHandler(_keyEvent);
    _say(
      'started on $operatingSystem $operatingSystemVersion, '
      'logging to ${_log.path}',
    );
    unawaited(_readDistributions());
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_keyEvent);
    _focus.dispose();
    super.dispose();
  }

  Future<void> _readDistributions() async {
    final found = await (widget.wsl ?? Wsl()).distributions();
    if (!mounted) return;
    setState(
      () => _distributions = <String>[
        for (final each in found)
          if (each.running) each.name,
      ],
    );
    _say('running WSL distributions: ${_distributions.isEmpty ? 'none' : _distributions.join(', ')}');
  }

  bool _keyEvent(KeyEvent event) {
    final kind = switch (event) {
      KeyDownEvent() => 'down',
      KeyUpEvent() => 'up',
      _ => 'repeat',
    };
    _say(
      'key $kind: logical ${event.logicalKey.debugName ?? event.logicalKey.keyId} '
      '(0x${event.logicalKey.keyId.toRadixString(16)}), physical ${event.physicalKey.debugName ?? event.physicalKey.usbHidUsage}, '
      'character ${event.character == null ? 'none' : _shown(event.character!)}',
    );
    return false;
  }

  void _wheel(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final up = event.scrollDelta.dy < 0;
    _say(
      'wheel ${event.kind.name}: delta ${event.scrollDelta.dy.toStringAsFixed(1)} '
      '(${up ? 'up' : 'down'}); terminal in the alternate buffer: ${_terminal.isUsingAltBuffer}, '
      'mouse reports asked for: ${_terminal.mouseMode.name}; '
      'tmux would be sent ${_shown('\x1b[<${up ? 64 : 65};1;1M')}',
    );
  }

  Future<void> _sendThrough({required bool pseudoconsole}) async {
    final distribution = _distribution;
    if (distribution == null || _sent.isEmpty) return;
    setState(() => _busy = true);
    final bytes = List<int>.of(_sent);
    _say(
      'into $distribution ${pseudoconsole ? 'through a pseudoconsole, as the attach' : 'through pipes, as the relay'}: '
      '${bytes.length} bytes ${_shown(String.fromCharCodes(bytes))}',
    );
    try {
      final read = await (widget.throughWsl ?? throughWslForReal)(
        distribution,
        bytes,
        pseudoconsole: pseudoconsole,
      ).timeout(machineWait(const Duration(seconds: 30)));
      _say('od -c read in $distribution:\n$read');
    } on Object catch (failed) {
      _say('could not be sent: $failed');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _say(String line) {
    final stamped = '${DateTime.now().toIso8601String()} $line';
    _log.append(stamped);
    if (!mounted) {
      _lines.add(stamped);
      return;
    }
    setState(() => _lines.add(stamped));
  }

  /// [text] with every control character spelled out, so an escape or a carriage return is seen.
  static String _shown(String text) => text.runes
      .map((rune) {
        if (rune == 0x1b) return r'\e';
        if (rune == 0x0d) return r'\r';
        if (rune == 0x0a) return r'\n';
        if (rune == 0x09) return r'\t';
        if (rune < 0x20 || rune == 0x7f) return '\\x${rune.toRadixString(16).padLeft(2, '0')}';
        return String.fromCharCode(rune);
      })
      .join()
      .replaceAll(' ', '␠');

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Terminal diagnosis')),
    body: Padding(
      padding: const EdgeInsets.all(Space.small),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Wrap(
            spacing: Space.wide,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              MergeSemantics(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Switch(
                      key: const Key('diagnose-key-events-only'),
                      value: _keyEventsOnly,
                      onChanged: (on) {
                        setState(() => _keyEventsOnly = on);
                        _say('input path: ${on ? 'key events alone' : 'text input, as on Linux'}');
                      },
                    ),
                    const Text('Key events alone'),
                  ],
                ),
              ),
              DropdownButton<String>(
                key: const Key('diagnose-distribution'),
                hint: const Text('No WSL distribution'),
                value: _distribution,
                items: <DropdownMenuItem<String>>[
                  for (final each in _distributions) DropdownMenuItem(value: each, child: Text(each)),
                ],
                onChanged: (chosen) => setState(() => _distribution = chosen),
              ),
              OutlinedButton(
                key: const Key('diagnose-through-pipes'),
                onPressed: _distribution == null || _sent.isEmpty || _busy
                    ? null
                    : () => _sendThrough(pseudoconsole: false),
                child: const Text('Send through wsl.exe (pipes)'),
              ),
              OutlinedButton(
                key: const Key('diagnose-through-pseudoconsole'),
                onPressed: _distribution == null || _sent.isEmpty || _busy
                    ? null
                    : () => _sendThrough(pseudoconsole: true),
                child: const Text('Send through wsl.exe (pseudoconsole)'),
              ),
              TextButton(
                key: const Key('diagnose-clear'),
                onPressed: () {
                  _sent.clear();
                  _say('what was typed is cleared');
                },
                child: const Text('Clear what was typed'),
              ),
            ],
          ),
          SizedBox(
            height: Sizes.diagnosisTerminal,
            child: Listener(
              key: const Key('diagnose-wheel'),
              onPointerSignal: _wheel,
              child: ColoredBox(
                color: TerminalLook.background,
                child: TerminalView(
                  _terminal,
                  key: ValueKey<bool>(_keyEventsOnly),
                  theme: TerminalLook.theme,
                  focusNode: _focus,
                  autofocus: true,
                  hardwareKeyboardOnly: _keyEventsOnly,
                ),
              ),
            ),
          ),
          const SizedBox(height: Space.small),
          Text('Logged to ${_log.path}', style: Theme.of(context).textTheme.bodySmall),
          Expanded(
            child: ListView(
              key: const Key('diagnose-lines'),
              reverse: true,
              children: <Widget>[
                for (final line in _lines.reversed)
                  SelectableText(line, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// The diagnosis as a window of its own.
class TerminalDiagnosisApp extends StatelessWidget {
  /// Constructor, with nothing to take.
  const TerminalDiagnosisApp({super.key});

  @override
  Widget build(BuildContext context) =>
      const MaterialApp(title: 'Porelo terminal diagnosis', home: TerminalDiagnosis());
}
