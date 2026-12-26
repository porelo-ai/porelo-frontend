import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'owned_process.dart';
import '../wire/limit_factors.dart';

/// What one local command answered.
typedef Ran = ({int code, String out, String err});

/// Runs one program on this computer, with credentials only in its environment or standard input.
typedef RunHere = Future<Ran> Function(
  String program,
  List<String> arguments, {
  String? inDirectory,
  Map<String, String> environment,
  String? input,
});

/// How long one local command may run before it is ended and refused as [WorkspaceRefused].
Duration runHereLimit = const Duration(minutes: 5);

/// Runs a process with this computer's environment plus [environment], reading and writing it in [encoding]. [started]
/// is told of it at once, for a caller that may end it before it answered.
Future<Ran> runHere(
  String program,
  List<String> arguments, {
  String? inDirectory,
  Map<String, String> environment = const <String, String>{},
  String? input,
  Encoding encoding = systemEncoding,
  void Function(Process process)? started,
}) async {
  final process = await Process.start(program, arguments, workingDirectory: inDirectory, environment: environment);
  started?.call(process);
  final out = _Gathered(process.stdout.transform(encoding.decoder));
  final err = _Gathered(process.stderr.transform(encoding.decoder));
  _feed(process, (stdin) {
    stdin.encoding = encoding;
    if (input != null) stdin.write(input);
  });
  return _answered(process, program, arguments, out: out, err: err);
}

/// Writes [process]'s input beside the wait for its end, never before it: a program that does not read it would hold
/// the write without bound, and the limit would never begin.
void _feed(Process process, void Function(IOSink stdin) write) {
  unawaited(
    Future(() async {
      write(process.stdin);
      await process.stdin.close();
    }).catchError((Object _) {
      // The program ended, or was ended, before taking all of it; its exit code and its words say why.
    }),
  );
}

/// [process]'s answer; once it outlived [runHereLimit] it is ended and refused with a sentence that says so, which
/// every caller shows, where an exit code would be worded as the command's own refusal.
///
/// Its output is waited for only briefly after it ended: a child it left behind, such as ssh's master, can hold the
/// pipes open long after.
Future<Ran> _answered(
  Process process,
  String program,
  List<String> arguments, {
  required _Gathered out,
  required _Gathered err,
}) async {
  int? code;
  try {
    code = await process.exitCode.timeout(machineWait(runHereLimit));
  } on TimeoutException {
    await stopOwnedProcess(process).catchError((Object _) {});
  }
  // Both streams are waited for at once: a child holding both open costs their grace once, not twice.
  final [said, saidAside] = await Future.wait([out.soFar(), err.soFar()]);
  if (code == null) throw WorkspaceRefused(_hung(program, arguments));
  return (code: code, out: said, err: saidAside);
}

/// One output stream's words as they arrive, so what came before a child held the pipe open is never lost.
class _Gathered {
  _Gathered(Stream<String> words) {
    words.listen(_words.write, onDone: _done.complete, onError: (Object _) {}, cancelOnError: false);
  }

  final _words = StringBuffer();
  final _done = Completer<void>();

  /// Everything once the stream ended, or what came within two seconds more.
  Future<String> soFar() async {
    await _done.future.timeout(const Duration(seconds: 2), onTimeout: () {});
    return _words.toString();
  }
}

/// What to say of [program] ended at [runHereLimit]: which command, that it was ended, and what to do.
String _hung(String program, List<String> arguments) {
  // On Windows a program is named by a path with backslashes and `.exe`.
  final command = program.split(RegExp(r'[/\\]')).last.replaceFirst(RegExp(r'\.exe$'), '');
  final name = [command, ?arguments.firstOrNull].join(' ');
  final limit = runHereLimit.inMinutes >= 1 ? '${runHereLimit.inMinutes} minutes' : '${runHereLimit.inSeconds} seconds';
  final what = switch (command) {
    'git' => 'Check that this computer reaches the network and the forge, then try again.',
    'porelo' => "Check that this computer reaches the machine and the forge, then try again; Porelo's own log says where it waited.",
    'porelo-client' => 'Check that this computer reaches the forge and the machine, then try again.',
    'keepassxc-cli' => 'Check that the KeePassXC database file can be read, then try again.',
    _ => 'Try again; if it waits again, run it in a terminal to see what it waits for.',
  };
  return '`$name` gave no answer within $limit and was ended. $what';
}

/// A local operation's safe refusal, without private command diagnostics.
class WorkspaceRefused implements Exception {
  /// Keeps a sentence that is safe to show.
  const WorkspaceRefused(this.words);

  /// The safe explanation.
  final String words;

  @override
  String toString() => words;
}
