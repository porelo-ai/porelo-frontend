import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'limit_factors.dart' show hostMachineWait;
import 'programs.dart';
import 'steps.dart' show Exit;

/// A command that asks in the terminal ends without its work, with why; never the value that was wrong.
class CommandRefused implements Exception {
  /// Keeps why, what helps and the exit code.
  const CommandRefused(this.words, {this.help = '', this.code = Exit.refused});

  /// Why, without its full stop.
  final String words;

  /// What helps, as a sentence after it, or empty.
  final String help;

  /// What the command exits with.
  final int code;
}

/// The person's terminal, as a command uses it that asks for a secret: what is typed is not drawn, an interrupt ends the
/// command with the echo back on, and a program it starts is ended with it.
class PersonTerminal {
  /// Starts every program without [withheldVariable], the variable a secret came in.
  PersonTerminal({this.withheldVariable});

  /// The variable of the environment that no program started here inherits.
  final String? withheldVariable;

  static const _endLimit = Duration(seconds: 2);
  static const _interruptLimit = Duration(seconds: 1);
  static const _sshFailed = 255;
  static const _lineFeed = 0x0a;
  static const _carriageReturn = 0x0d;

  final _stopping = Completer<int>();
  Future<Process>? _running;
  Future<void>? _unbroken;
  bool _stopped = false;
  bool _settled = false;

  /// Whether the person ended the command.
  bool get stopped => _stopped;

  /// Runs [work] to its end and answers its exit code, or the interrupt's own.
  ///
  /// [interrupted] is what is then said; [ending] stands after the words of a refusal.
  Future<int> run(
    Future<int> Function() work, {
    required String Function() interrupted,
    required String Function() ending,
  }) async {
    stdout.encoding = utf8;
    stderr.encoding = utf8;
    void stop(int code) {
      if (_stopping.isCompleted || _settled) return;
      _stopped = true;
      _stopping.complete(code);
    }

    // Heard before the echo goes, so that no interrupt between the two leaves the terminal silent.
    final watches = [
      ProcessSignal.sigint.watch().listen((_) => stop(130)),
      ProcessSignal.sighup.watch().listen((_) => stop(129)),
      if (!Platform.isWindows) ProcessSignal.sigterm.watch().listen((_) => stop(143)),
    ];
    var hidden = false;
    try {
      hidden = _hideInput();
      final code = await Future.any([work(), _stopping.future]);
      if (_stopped) {
        await _endRunning();
        await _unbroken?.then((_) {}, onError: (Object _) {});
      }
      // A terminal that hung up shows nothing more.
      if (_stopped && code != 129) stderr.writeln(interrupted());
      return code;
    } on CommandRefused catch (refused) {
      stderr.writeln('${refused.words}${ending()}.${refused.help}');
      return refused.code;
    } finally {
      if (hidden) _showInput();
      for (final watch in watches) {
        unawaited(watch.cancel());
      }
    }
  }

  /// Runs [work], which an interrupt does not cut short: it looks at [stopped] and puts back what it did.
  Future<T> unbroken<T>(Future<T> Function() work) {
    final running = work();
    _unbroken = running;
    return running.whenComplete(() => _unbroken = null);
  }

  /// Ends the program that runs, by force where it does not end soon, and waits for it: it may hold the secret.
  Future<void> _endRunning() async {
    final Process process;
    try {
      final running = _running;
      if (running == null) return;
      process = await running;
    } on ProcessException {
      return;
    }
    process.kill();
    await process.exitCode.timeout(
      hostMachineWait(_endLimit),
      onTimeout: () {
        process.kill(ProcessSignal.sigkill);
        return process.exitCode;
      },
    );
  }

  /// Lets no interrupt undo or deny what is now done.
  void settle() => _settled = true;

  /// Turns the terminal's echo off and answers whether it was on; where no terminal is, nothing is drawn anyway.
  bool _hideInput() {
    if (!stdin.hasTerminal) return false;
    try {
      final shown = stdin.echoMode;
      stdin.echoMode = false;
      return shown;
    } on StdinException {
      throw const CommandRefused('The terminal would show what is typed, so nothing was asked');
    }
  }

  void _showInput() {
    try {
      stdin.echoMode = true;
    } on StdinException {
      // The terminal went away, and its echo with it.
    }
  }

  /// The path of the system's own ssh, or of [standIn].
  String ssh(String? standIn) {
    final String program;
    try {
      program = standIn ?? systemOpenSsh('ssh');
    } on ProgramRefused catch (refused) {
      throw CommandRefused(refused.message);
    }
    if (!File(program).existsSync()) throw CommandRefused('There is no ssh at $program');
    return program;
  }

  /// Starts [program], which an interrupt ends.
  Future<Process> start(String program, List<String> arguments, {Map<String, String> more = const {}}) async {
    if (_stopped) throw const CommandRefused('Interrupted');
    final environment = {...Platform.environment, ...more}..remove(withheldVariable);
    try {
      return await (_running = Process.start(
        program,
        arguments,
        environment: environment,
        includeParentEnvironment: false,
      ));
    } on ProcessException catch (error) {
      throw CommandRefused('$program does not start (${error.message})');
    }
  }

  /// The exit code of [process], an ssh; where an interrupt may have ended it, that interrupt is waited for first.
  ///
  /// Ctrl-C reaches ssh and this command at once, and ssh's end may be heard before this command's own signal.
  Future<int> ended(Process process) async {
    final code = await process.exitCode;
    if (code < 0 || code == _sshFailed) {
      await _stopping.future.timeout(hostMachineWait(_interruptLimit), onTimeout: () => code);
    }
    return code;
  }

  /// Writes [lines] to [process], each ended by a line feed, and closes its input.
  static Future<void> feed(Process process, List<String> lines) async {
    try {
      for (final line in lines) {
        process.stdin.add(utf8.encode('$line\n'));
      }
      await process.stdin.close();
    } on IOException {
      // It ended before it read; its exit code and words say why.
    }
  }

  /// Asks with [prompt] and answers the line typed, or null where the input ended before one was complete; it is drawn
  /// only where [shown].
  Future<String?> ask(String prompt, {bool shown = false}) async {
    final drawn = shown && stdin.hasTerminal;
    if (drawn) _showInput();
    say(prompt);
    final line = await _line();
    if (drawn && !_stopped) _hideInput();
    // The person's own line end is not echoed either.
    if (!drawn) say('\n');
    if (line == null) return null;
    try {
      return utf8.decode(line);
    } on FormatException {
      throw const CommandRefused('What was typed is no UTF-8 text');
    }
  }

  /// The next line, or null where the input ended before one was complete.
  ///
  /// Read in an isolate of its own: a read that blocks here would hear no interrupt, and Dart's stream of a terminal does
  /// not tell its end (Ctrl-D). It takes one line and no more, so what is typed later stays with the terminal.
  static Future<List<int>?> _line() => Isolate.run(_readLine);

  static List<int>? _readLine() {
    final line = <int>[];
    while (true) {
      final int byte;
      try {
        byte = stdin.readByteSync();
      } on StdinException {
        // The terminal went away.
        return null;
      }
      if (byte < 0) return null;
      if (byte == _lineFeed) break;
      line.add(byte);
    }
    if (line.isNotEmpty && line.last == _carriageReturn) line.removeLast();
    return line;
  }

  /// Writes [words] for the person as they are, unless the command was ended.
  void say(String words) {
    if (!_stopped) stderr.write(words);
  }
}
