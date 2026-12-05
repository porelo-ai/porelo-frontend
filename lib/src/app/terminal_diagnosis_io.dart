import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show visibleForTesting;

import '../wire/limit_factors.dart';
import 'conpty.dart';
import 'desk.dart';
import 'pty.dart';
import 'wsl.dart';

/// The file the terminal diagnosis writes its lines to, for the person to send back.
class DiagnosisLog {
  /// Constructor taking the file's [path].
  DiagnosisLog(this.path);

  /// `porelo-terminal-diagnose.txt` in the system's temporary folder (`%TEMP%` on Windows).
  DiagnosisLog.inTemporaryFolder()
    : path = desk.join(<String>[Directory.systemTemp.path, 'porelo-terminal-diagnose.txt']);

  /// Where the lines go.
  final String path;

  /// Adds [line]; a file that cannot be written is let be, as the screen still shows the line.
  void append(String line) {
    try {
      File(path).writeAsStringSync('$line\n', mode: FileMode.append, flush: true);
    } on FileSystemException {
      // The screen still shows it.
    }
  }
}

/// What `wsl.exe` carries, read back in the distribution: a raw terminal, so nothing is turned into
/// something else on the way, and exactly as many bytes as were sent, so `od` ends by itself.
Future<String> throughWslForReal(
  String distribution,
  List<int> bytes, {
  required bool pseudoconsole,
  @visibleForTesting String wslExe = 'wsl.exe',
}) async {
  final command = Wsl.runIn(distribution, <String>[
    'sh',
    '-c',
    r'stty raw -echo 2>/dev/null; head -c "$1" | od -c',
    'sh',
    '${bytes.length}',
  ]);
  command[0] = wslExe;
  if (!pseudoconsole) {
    final process = await Process.start(command.first, command.sublist(1));
    process.stdin.add(bytes);
    await process.stdin.close();
    final out = await process.stdout.transform(const Utf8Decoder(allowMalformed: true)).join();
    final err = await process.stderr.transform(const Utf8Decoder(allowMalformed: true)).join();
    await process.exitCode;
    return '$out$err';
  }
  final SessionChannel channel = desk.isWindows
      ? ConPty.start(command.first, command.sublist(1))
      : Pty.start(command.first, command.sublist(1));
  final read = StringBuffer();
  final reading = channel.output.listen((chunk) => read.write(utf8.decode(chunk, allowMalformed: true)));
  // Given a moment to set the terminal raw before anything arrives.
  await Future<void>.delayed(const Duration(seconds: 2));
  channel.send(String.fromCharCodes(bytes));
  await channel.ended.timeout(machineWait(const Duration(seconds: 20)), onTimeout: () => -1);
  await reading.cancel();
  await channel.close();
  return read.toString();
}
