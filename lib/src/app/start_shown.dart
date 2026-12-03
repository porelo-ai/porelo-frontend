import 'dart:async';

import 'package:porelo_frontend/client.dart';

import 'fleet_backend.dart';
import 'operations.dart';

/// A start that went through answers CREATE, RESUME or RERUN; an older Porelo bringing a task back answers no action, exit 0.
/// One that made its task and then failed answers its action with an exit code other than 0: no task stands.
bool startStands(StartProgress answer) => switch ((answer.action, answer.exitCode)) {
  (_, final code?) when code != 0 => false,
  (null, final code) => code == 0,
  (final action?, _) => action.starts,
};

/// What the machine's `Agents` answer calls [agent], or empty where it does not answer or label it.
Future<String> agentLabelOn(FleetBackend backend, String agent) async {
  try {
    return (await backend.agentsOn()).agents.where((each) => each.name == agent).firstOrNull?.label ?? '';
  } on Exception {
    return '';
  }
}

/// A start's progress as one of the window's operations, made once Start says its first line or step: a start
/// refused before it says anything is said where it was asked for, once, and makes no operation.
/// A start as an operation, from its first event until its agent runs or it was refused.
class StartShown {
  /// Takes the operations, the title and the machine's name.
  StartShown(this.operations, {required this.title, required this.machine, this.open});

  /// The window's operations as they are when Start says something, none once the window is gone.
  final Operations? Function() operations;

  /// What the operation is called.
  final String title;

  /// The machine's name.
  final String machine;

  /// Opens the operation once made, for a start the person pressed; null for one nobody pressed.
  final void Function(String id)? open;

  StreamController<Object>? _output;
  bool _ended = false;

  /// Makes the operation, where it is not made yet.
  void begin() {
    final run = operations();
    if (run == null || _output != null || _ended) return;
    final output = _output = StreamController<Object>();
    final operation = run.run(title: title, machine: machine, output: output.stream);
    open?.call(operation.id);
  }

  /// Adds what Start said.
  void add(StartEvent event) {
    begin();
    _output?.add(event);
  }

  /// Ends the operation as failed, in the words every start path says [refusal] in.
  void refused(Object refusal) {
    final output = _output;
    if (output == null) return;
    _ended = true;
    _output = null;
    output.addError(refusal);
    unawaited(output.close());
  }

  /// Ends the operation as done.
  void done() {
    final output = _output;
    _ended = true;
    _output = null;
    unawaited(output?.close());
  }
}

/// A refusal already in words.
class StartSaid implements Exception {
  /// Takes the words.
  const StartSaid(this.words);

  /// The words.
  final String words;

  @override
  String toString() => words;
}

/// What a refused Start printed, on one line with its last line first: Porelo ends with why the task cannot start,
/// and the lines above it (a table of what it checked) follow after a dash, apart from each other, since the board's
/// line keeps no line breaks.
String reasonFirst(List<String> printed) {
  final lines = [
    for (final line in printed.join('\n').split('\n'))
      if (line.trim().isNotEmpty) line.trim().replaceAll(RegExp(r'\s+'), ' '),
  ];
  if (lines.length < 2) return lines.join();
  return '${lines.last} — ${lines.take(lines.length - 1).join(' · ')}';
}
