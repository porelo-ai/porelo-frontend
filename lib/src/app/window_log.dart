import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:porelo_block/trace.dart';

import '../telemetry/cleaned_words.dart';
import '../telemetry/telemetry.dart' show SentLevel, SentLine;
import '../wire/limit_factors.dart';
import 'desk.dart';

/// How much a log entry matters, least first. The log keeps an entry at the level in force or above.
enum LogLevel {
  /// What the window asked and was answered.
  debug('DEBUG', SentLevel.debug),

  /// What a refresh, a start or a person's decision did, and what left *Needs you*.
  info('INFO', SentLevel.info),

  /// A call to a machine that failed, or what the window could not do.
  warn('WARN', SentLevel.warn),

  /// What the window itself got wrong.
  error('ERROR', SentLevel.error);

  const LogLevel(this.word, this.sent);

  /// How the level reads in a line of the log.
  final String word;

  /// How a collector is told the level.
  final SentLevel sent;
}

/// The window's own log, `frontend.log` in `logs` under the window's state folder, beside those of other Porelo programs.
///
/// **One line per entry**: its time in UTC, its level, the machine it is about where there is one, and its words. A
/// line break in the words is written as `\n`, so one entry never reads as two. Only what the window shows a person
/// anyway is written, never a credential's value. An entry written while a trace runs ends with that trace's id.
///
/// **Its words stay on this computer**: a program's or a person's words stand in them, which no cleaning finds. A
/// collector is told the entry's fixed sentence alone, `sent` in each call, beside its level, trace and type of error;
/// the trace's id leads from there to the line in the file.
///
/// **Bounded**: past [maxBytes] the file becomes `frontend.log.1`, the older ones move up one, and only [kept] of
/// them stay.
///
/// **Its owner's alone**: no line stands in a file before that file is closed to others, whatever the umask.
///
/// **Never in the way**: a folder that cannot be written is said once, on standard error, and the window goes on
/// without its log.
class WindowLog {
  /// A log writing into [directory] at [level], INFO where none is given. [clock], [complain] and [keepPrivate] are
  /// for a test.
  WindowLog(
    String this.directory, {
    ValueListenable<LogLevel>? level,
    DateTime Function()? clock,
    this.maxBytes = 10 * 1024 * 1024,
    this.kept = 3,
    void Function(String words)? complain,
    Future<void> Function(String path, {bool directory})? keepPrivate,
  }) : level = level ?? ValueNotifier<LogLevel>(LogLevel.info),
       _clock = clock ?? DateTime.now,
       _complain = complain ?? stderr.writeln,
       _keepPrivate = keepPrivate ?? _byTheDesk;

  /// A log that writes nothing: what the window uses until it named its folder, and what a test sees unless it sets
  /// one, so no test writes into a person's state folder.
  WindowLog.off()
    : directory = null,
      level = ValueNotifier<LogLevel>(LogLevel.info),
      maxBytes = 0,
      kept = 0,
      _clock = DateTime.now,
      _complain = _quiet,
      _keepPrivate = _none;

  /// The name of the file written now.
  static const fileName = 'frontend.log';

  /// The folder the log is written into, or null for a log that writes nothing.
  final String? directory;

  /// The level in force, read at every entry, so a change counts from the next one.
  final ValueListenable<LogLevel> level;

  /// How long one file grows, in bytes, before a new one is started.
  final int maxBytes;

  /// How many older files are kept.
  final int kept;

  /// Takes each entry kept, for the collectors; null while none is told.
  void Function(SentLine line)? onward;

  /// What a collector is told of an entry whose place in the program names no sentence.
  static const withoutSentence = 'An entry the window keeps on its own computer.';

  final DateTime Function() _clock;
  final void Function(String words) _complain;
  final Future<void> Function(String path, {bool directory}) _keepPrivate;

  bool _ready = false;
  bool _complained = false;
  bool _saidNotClosed = false;
  int _size = 0;

  /// The lines written while the file, and the folder where this log made it, is closed to others, kept for when it is.
  List<String>? _held;
  Future<void> _closing = Future<void>.value();

  /// Closes the files there already to others, and completes once every line written so far stands in the file: asked
  /// for at the window's start, and before it exits. A closing that never ends is not waited for longer than its limit.
  Future<void> ready() async {
    final folder = directory;
    if (folder == null) return;
    try {
      _prepare(folder);
    } on FileSystemException catch (failure) {
      _failed(folder, failure);
    }
    while (_held != null) {
      await _closing;
    }
  }

  /// What the window asked and was answered.
  void debug(String words, {String? machine, String? sent, Object? error}) =>
      write(LogLevel.debug, words, machine: machine, sent: sent, error: error);

  /// What a refresh, a start or a decision did.
  void info(String words, {String? machine, String? sent, Object? error}) =>
      write(LogLevel.info, words, machine: machine, sent: sent, error: error);

  /// What failed on a machine or could not be done.
  void warn(String words, {String? machine, String? sent, Object? error}) =>
      write(LogLevel.warn, words, machine: machine, sent: sent, error: error);

  /// What the window itself got wrong.
  void error(String words, {String? machine, String? sent, Object? error}) =>
      write(LogLevel.error, words, machine: machine, sent: sent, error: error);

  /// Writes [words] at [at], about [machine] where there is one, when [at] is at the level in force or above. A
  /// collector is told [sent], a sentence written in the program with nothing put into it, and the type of [error].
  void write(LogLevel at, String words, {String? machine, String? sent, Object? error}) {
    final folder = directory;
    if (folder == null || at.index < level.value.index) return;
    final about = machine == null || machine.isEmpty ? '' : '[${_oneLine(machine)}] ';
    final now = DateTime.fromMillisecondsSinceEpoch(_clock().millisecondsSinceEpoch, isUtc: true);
    final trace = Trace.current ?? _traceOfItsOwn(about.isEmpty ? null : machine);
    final traced = trace == null ? '' : ' trace=${trace.traceId}';
    final line = '${now.toIso8601String()} ${at.word.padRight(5)} $about${_oneLine(words)}$traced\n';
    onward?.call(
      SentLine(
        at: now,
        level: at.sent,
        words: cleanedWords(sent ?? withoutSentence),
        context: trace,
        machine: about.isEmpty ? null : machine,
        errorType: error == null ? null : '${error.runtimeType}'.split('<').first,
      ),
    );
    try {
      _prepare(folder);
      _take(folder, line);
    } on FileSystemException catch (failure) {
      _failed(folder, failure);
    }
  }

  // An entry written where no span runs would lead nowhere from a collector: it gets one, in the action going on or alone,
  // and the collector of the machine it is about gets that one too.
  static TraceContext? _traceOfItsOwn(String? machine) {
    final span = Trace.start('log/entry');
    if (machine != null) span.run(() => Trace.reaches(machine));
    return (span..end()).context;
  }

  void _take(String folder, String line) {
    if (_held case final held?) {
      held.add(line);
    } else {
      _append(folder, line);
    }
  }

  void _append(String folder, String line) {
    final bytes = utf8.encode(line).length;
    final file = File('$folder/$fileName');
    if (_size + bytes > maxBytes) {
      // Another window may have written to it, or started it anew: its own length decides, not this count.
      _size = file.existsSync() ? file.lengthSync() : 0;
      if (_size > 0 && _size + bytes > maxBytes) _rotate(folder);
    }
    if (!file.existsSync()) {
      _hold(folder, <String>[fileName], first: line);
      return;
    }
    file.writeAsStringSync(line, mode: FileMode.append);
    _size += bytes;
  }

  void _failed(String folder, FileSystemException failure) {
    _ready = false;
    if (_complained) return;
    _complained = true;
    _complain('Porelo cannot write its log in $folder, and goes on without it: ${failure.message}.');
  }

  void _prepare(String folder) {
    if (_ready || _held != null) return;
    final logs = Directory(folder);
    final made = !logs.existsSync();
    if (made) logs.createSync(recursive: true);
    final file = File('$folder/$fileName');
    _size = file.existsSync() ? file.lengthSync() : 0;
    _ready = true;
    _hold(folder, <String>[fileName, for (var index = 1; index <= kept; index++) '$fileName.$index'], made: made);
  }

  /// Holds every line back, [first] the first of them, until the files [names] are closed to others, and the folder
  /// where this log [made] it: it is shared with other Porelo programs' logs, and the umask may let others read both.
  /// The lines follow then, closed or not, and at the latest after [_closesWithin].
  void _hold(String folder, List<String> names, {String? first, bool made = false}) {
    final held = _held = <String>[?first];
    _closing = _close(folder, names, made: made)
        .timeout(
          machineWait(_closesWithin),
          onTimeout: () {
            _createMissing(folder);
            _sayNotClosed(folder, 'the program that closes it did not end');
          },
        )
        .then<void>((_) {
          _held = null;
          for (final line in held) {
            _take(folder, line);
          }
        })
        .catchError((Object failure) {
          if (identical(_held, held)) _held = null;
          _failed(folder, failure as FileSystemException);
        }, test: (failure) => failure is FileSystemException);
  }

  static const Duration _closesWithin = Duration(seconds: 5);

  void _sayNotClosed(String path, Object why) {
    if (_saidNotClosed) return;
    _saidNotClosed = true;
    _complain('Porelo could not keep its log $path to its owner, and writes it all the same: $why');
  }

  void _createMissing(String folder) {
    final file = File('$folder/$fileName');
    if (!file.existsSync()) file.createSync();
  }

  Future<void> _close(String folder, List<String> names, {required bool made}) async {
    if (made) {
      try {
        await _keepPrivate(folder, directory: true);
      } on Object {
        // Its files are closed by themselves.
      }
    }
    _createMissing(folder);
    for (final name in names) {
      // As the program that closes it reads a path, which may take "/" for an option.
      final path = '$folder${Platform.pathSeparator}$name';
      if (!File(path).existsSync()) continue;
      try {
        await _keepPrivate(path);
      } on Object catch (failure) {
        _sayNotClosed(path, failure);
      }
    }
  }

  void _rotate(String folder) {
    String named(int index) => index == 0 ? '$folder/$fileName' : '$folder/$fileName.$index';
    final oldest = File(named(kept));
    if (oldest.existsSync()) oldest.deleteSync();
    for (var index = kept - 1; index >= 0; index--) {
      final file = File(named(index));
      if (file.existsSync()) file.renameSync(named(index + 1));
    }
    _size = 0;
  }

  static String _oneLine(String words) => words.replaceAll('\r', r'\r').replaceAll('\n', r'\n');

  static void _quiet(String _) {}

  static Future<void> _none(String _, {bool directory = false}) async {}

  static Future<void> _byTheDesk(String path, {bool directory = false}) => desk.keepPrivate(path, directory: directory);
}

/// The folder the window's log is written into: `logs` under the window's state folder on [desk].
String windowLogFolder(Desk desk) => desk.join(<String>[desk.state, 'logs']);

/// The file the window writes its log into now, in [windowLogFolder].
String windowLogFile(Desk desk) => desk.join(<String>[windowLogFolder(desk), WindowLog.fileName]);

/// The window's log. Off until `main` names its folder; a test that reads the log sets one of its own and puts this
/// back.
WindowLog windowLog = WindowLog.off();
