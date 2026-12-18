import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// One run of the entry, driven by the test: what it was started with, what it got on its input, and its lines.
class EntryProcess extends Fake implements Process {
  EntryProcess(this.command) {
    _input.stream.listen(given.addAll);
    _stdin = IOSink(_input.sink);
  }

  final List<String> command;
  final List<int> given = [];
  final _input = StreamController<List<int>>();
  final _output = StreamController<List<int>>();
  final _errors = StreamController<List<int>>();
  final _exit = Completer<int>();
  late final IOSink _stdin;

  void line(Map<String, Object?> fields) => _output.add(utf8.encode('${jsonEncode({'v': 1, ...fields})}\n'));

  /// Writes [text] to standard output as one line, as the entry printed it.
  void rawLine(String text) => _output.add(utf8.encode('$text\n'));

  /// Writes [text] to standard error.
  void say(String text) => _errors.add(utf8.encode(text));

  /// Writes [bytes] as they are to standard output.
  void raw(List<int> bytes) => _output.add(bytes);

  void end(int code) {
    unawaited(_output.close());
    unawaited(_errors.close());
    _exit.complete(code);
  }

  /// Ends the program while a child of it, such as ssh's master, still holds its pipes.
  void leave(int code) => _exit.complete(code);

  /// Whether somebody still reads what it writes.
  bool get read => _output.hasListener || _errors.hasListener;

  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) => true;
  @override
  IOSink get stdin => _stdin;
  @override
  Stream<List<int>> get stdout => _output.stream;
  @override
  Stream<List<int>> get stderr => _errors.stream;
  @override
  Future<int> get exitCode => _exit.future;
}
