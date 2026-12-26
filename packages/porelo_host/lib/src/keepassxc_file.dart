import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'limit_factors.dart' show hostMachineWait;
import 'person_terminal.dart';
import 'program_place.dart';
import 'programs.dart';
import 'secrets_file.dart';

/// A KeePassXC file, opened by KeePassXC's own command line with the master password the person types.
///
/// The password and what is written reach it by its standard input alone, and none of its words shown here hold them.
class KeepassxcFile {
  /// Opens [file] by the command line at [place], asking in [terminal].
  KeepassxcFile(this.file, {required this.terminal, required this.place});

  /// The file's path.
  final String file;

  /// Where the password is asked.
  final PersonTerminal terminal;

  /// Where KeePassXC's command line lies.
  final ProgramPlace Function() place;

  static const _tries = 3;
  static const _startLimit = Duration(seconds: 30);

  // Windows' "a library this program needs is not there".
  static const _libraryMissing = 0xc0000135;

  late final String _program;
  late final String _master;
  late final Set<String> _entries;

  /// Whether the opened file has [entry], a path below its root group; a group ends with a slash.
  bool has(String entry) => _entries.contains(entry);

  /// Checks what can be checked before the password is asked; [instead] is what else a person without KeePassXC can do.
  Future<void> check({String instead = ''}) async {
    final ProgramPlace found;
    try {
      found = place();
      if (!found.isThere) {
        throw CommandRefused(
          "KeePassXC's command line is not at ${found.program}, so $file cannot be opened",
          help: ' Install KeePassXC there$instead.',
        );
      }
      await found.check();
    } on ProgramRefused catch (refused) {
      throw CommandRefused("KeePassXC's command line is not used: ${refused.message}");
    }
    _program = found.program;
    // Said before the password is asked, never taken for a wrong one afterwards.
    final starts = await _run(const ['--version'], limit: hostMachineWait(_startLimit));
    if (starts.code != 0) throw CommandRefused(_didNotStart(starts));
    try {
      await (await File(file).open()).close();
    } on FileSystemException catch (error) {
      throw CommandRefused('$file cannot be read (${error.osError?.message ?? error.message})');
    }
  }

  /// Asks for the master password until it opens the file, three times at most.
  Future<void> open() async {
    for (var attempt = 1; ; attempt++) {
      final master = await terminal.ask('The master password of $file: ');
      if (master == null) throw const CommandRefused('No master password was typed');
      if (master.isEmpty) throw const CommandRefused('A master password cannot be empty');
      final listed = await _run(['ls', '-q', '-R', '-f', file], input: [master]);
      if (listed.code == 0) {
        _master = master;
        _entries = const LineSplitter().convert(utf8.decode(listed.out, allowMalformed: true)).toSet();
        return;
      }
      // 1 is KeePassXC's own refusal; any other end is no answer about the password.
      if (listed.code != 1) throw CommandRefused('KeePassXC did not open $file (${_said(listed)})');
      if (attempt == _tries) {
        throw CommandRefused('$file did not open with that password $_tries times (${_said(listed)})');
      }
      terminal.say('$file did not open with that password (${_said(listed)}); type it again.\n');
    }
  }

  /// The password of [entry], without its line end, or null where it is empty.
  Future<String?> read(String entry) async {
    final read = await _run(['show', '-s', '-a', 'password', file, entry], input: [_master]);
    if (read.code != 0) throw CommandRefused('$entry could not be read (${_said(read)})');
    try {
      final value = utf8.decode(read.out).replaceFirst(RegExp(r'\r?\n$'), '');
      return value.isEmpty ? null : value;
    } on FormatException {
      throw CommandRefused('$entry holds no text');
    }
  }

  /// Keeps [value], one line, as the password of [entry] in [group], and reads it back.
  Future<void> write(String group, String entry, String value) async {
    if (!has('$group/')) {
      final made = await _run(['mkdir', '-q', file, group], input: [_master]);
      if (made.code != 0) throw CommandRefused('The group $group could not be added to $file (${_said(made)})');
    }
    final path = '$group/$entry';
    final written = await _run([has(path) ? 'edit' : 'add', '-q', '-p', file, path], input: [_master, value]);
    if (written.code != 0) throw CommandRefused('$path could not be written to $file (${_said(written)})');
    if (await read(path) != value) throw CommandRefused('$path was not read back from $file as it was written');
  }

  String _didNotStart(_Ended ended) => (ended.code & 0xffffffff) == _libraryMissing
      ? "KeePassXC's command line does not start (${_code(ended.code)}): a Windows library is missing; run "
            "vc_redist.x64.exe in KeePassXC's folder"
      : "KeePassXC's command line does not start (${_said(ended)})";

  static String _said(_Ended ended) => ended.words.isEmpty ? _code(ended.code) : ended.words;

  static String _code(int code) => code < 0 && Platform.isWindows
      ? 'exit code $code, ${(code & 0xffffffff).toRadixString(16).toUpperCase()}'
      : 'exit code $code';

  /// Runs the command line, [input] as lines on its standard input alone, for [limit] at most.
  Future<_Ended> _run(List<String> arguments, {List<String> input = const [], Duration? limit}) async {
    final process = await terminal.start(_program, arguments, more: const {'ENCODING_OVERRIDE': 'UTF-8'});
    final out = process.stdout.fold(<int>[], (all, chunk) => all..addAll(chunk));
    final errors = process.stderr.transform(const Utf8Decoder(allowMalformed: true)).join();
    await PersonTerminal.feed(process, input);
    final code = limit == null
        ? await process.exitCode
        : await process.exitCode.timeout(
            limit,
            onTimeout: () {
              process.kill(ProcessSignal.sigkill);
              throw CommandRefused("KeePassXC's command line gave no answer within ${limit.inSeconds} seconds");
            },
          );
    return (code: code, out: await out, words: _cleaned(_without(input, await errors)));
  }

  /// [words] as one line that no terminal reads as a command.
  static String _cleaned(String words) => [
    for (final line in const LineSplitter().convert(words))
      if (line.replaceAll(SecretsFile.controlCharacters, '').trim() case final said when said.isNotEmpty) said,
  ].join(' ');

  /// [words] without [secrets], as they were given and as a program may have cleaned them before it said them.
  static String _without(List<String> secrets, String words) => [
    for (final secret in secrets) ...[secret, _cleaned(secret)],
  ].where((form) => form.isNotEmpty).fold(words, (text, form) => text.replaceAll(form, '[redacted]'));
}

/// What a run of KeePassXC's command line came to; its words never hold what it was given.
typedef _Ended = ({int code, List<int> out, String words});
