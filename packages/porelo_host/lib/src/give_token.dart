import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'host_card_ssh.dart' show HostCardSsh;
import 'host_file_name.dart' show HostFilesRefused;
import 'host_record.dart' show checkHostName;
import 'limit_factors.dart' show hostMachineWait;
import 'program_place.dart';
import 'programs.dart';
import 'project_transfer.dart' show organizationRefreshArguments;
import 'secrets_file.dart';
import 'steps.dart' show Exit;

/// What `porelo-host give-token` is asked: a host, its SSH config and where the token comes from; public values only.
class GiveTokenRequest {
  /// Names the host, its config and the source, refusing with a [FormatException] or [HostFilesRefused].
  GiveTokenRequest({
    required this.hostName,
    required this.config,
    required this.token,
    Map<String, String>? environment,
    bool? windows,
  }) {
    checkHostName(hostName);
    HostCardSsh.checkConfigPath(hostName, config, environment: environment, windows: windows ?? Platform.isWindows);
  }

  /// Reads the command line that [arguments] writes.
  ///
  /// What is wrong never repeats a value, since a person may have written a secret there by mistake.
  factory GiveTokenRequest.parse(List<String> arguments, {Map<String, String>? environment, bool? windows}) {
    final given = <String, String>{};
    for (var at = 0; at < arguments.length; at += 2) {
      final name = arguments[at];
      if (!const {'--host-name', '--ssh-config', '--typed', '--variable', '--keepassxc'}.contains(name)) {
        throw const FormatException('give-token has an unknown option');
      }
      if (at + 1 == arguments.length) throw FormatException('$name needs a value');
      if (given.containsKey(name)) throw FormatException('$name is given twice');
      given[name] = arguments[at + 1];
    }
    final sources = [
      if (given['--typed'] case final forge?) TypedCentralToken(forge),
      if (given['--variable'] case final variable?) EnvironmentCentralToken(variable),
      if (given['--keepassxc'] case final file?) SecretsFile(file, windows: windows),
    ];
    final host = given['--host-name'];
    final config = given['--ssh-config'];
    if (host == null || config == null || sources.length != 1) {
      throw const FormatException(
        'give-token needs --host-name, --ssh-config and one of --typed, --variable or --keepassxc',
      );
    }
    return GiveTokenRequest(
      hostName: host,
      config: config,
      token: sources.single,
      environment: environment,
      windows: windows,
    );
  }

  /// The host that takes the token.
  final String hostName;

  /// The SSH config that pins it.
  final String config;

  /// Where the token comes from.
  final CentralToken token;

  /// The verb and its options, to run porelo-host with.
  List<String> get arguments => ['give-token', '--host-name', hostName, '--ssh-config', config, ...token.arguments];
}

/// Asks for a host's token in the terminal this runs in and hands it to the host's `org refresh` over ssh.
///
/// The master password and the token reach another program by its standard input alone, and nothing this prints holds
/// them: neither its own words nor the host's lines.
class TokenGiver {
  /// Gives [request]'s token with the system's own ssh and KeePassXC; a test names stand-ins.
  TokenGiver(this.request, {this.ssh, this.keepassxc = ProgramPlace.keepassxc});

  /// What was asked.
  final GiveTokenRequest request;

  /// The ssh that is given the token, or null for the system's own.
  final String? ssh;

  /// Where KeePassXC's command line lies.
  final ProgramPlace Function() keepassxc;

  /// The entry of the KeePassXC file that holds the token, below its root group.
  static const entry = SecretsFile.centralTransferToken;

  static const _tries = 3;
  static const _startLimit = Duration(seconds: 30);
  static const _endLimit = Duration(seconds: 2);
  static const _lineFeed = 0x0a;
  static const _carriageReturn = 0x0d;

  // Windows' "a library this program needs is not there".
  static const _libraryMissing = 0xc0000135;

  Future<Process>? _running;
  bool _stopped = false;
  bool _sent = false;

  /// Runs to its end and answers the exit code: the host's own once the token was sent.
  Future<int> run() async {
    stdout.encoding = utf8;
    stderr.encoding = utf8;
    final interrupted = Completer<int>();
    void stop(int code) {
      if (interrupted.isCompleted) return;
      _stopped = true;
      interrupted.complete(code);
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
      final code = await Future.any([_give(), interrupted.future]);
      if (_stopped) await _endRunning();
      // A terminal that hung up shows nothing more.
      if (_stopped && code != 129) {
        stderr.writeln(
          _sent
              ? 'Interrupted after the token was sent; what ${request.hostName} did with it is not known.'
              : 'Interrupted; nothing was sent.',
        );
      }
      return code;
    } on _Refused catch (refused) {
      stderr.writeln('${refused.words}; nothing was sent.${refused.help}');
      return Exit.refused;
    } finally {
      if (hidden) _showInput();
      for (final watch in watches) {
        unawaited(watch.cancel());
      }
    }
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

  /// Turns the terminal's echo off and answers whether it was on; where no terminal is, nothing is drawn anyway.
  bool _hideInput() {
    if (!stdin.hasTerminal) return false;
    try {
      final shown = stdin.echoMode;
      stdin.echoMode = false;
      return shown;
    } on StdinException {
      throw const _Refused('The terminal would show what is typed, so nothing was asked');
    }
  }

  void _showInput() {
    try {
      stdin.echoMode = true;
    } on StdinException {
      // The terminal went away, and its echo with it.
    }
  }

  Future<int> _give() async {
    final String program;
    try {
      program = ssh ?? systemOpenSsh('ssh');
    } on ProgramRefused catch (refused) {
      throw _Refused(refused.message);
    }
    if (!File(program).existsSync()) throw _Refused('There is no ssh at $program');
    final token = switch (request.token) {
      final SecretsFile source => await _fromKeepassxc(source.file),
      final EnvironmentCentralToken source => _fromVariable(source.variable),
      final TypedCentralToken source => await _fromTerminal(source.forge),
    };
    if (token.contains(RegExp(r'\s')) || token.contains(SecretsFile.controlCharacters)) {
      throw const _Refused('The token must be one line without spaces or control characters');
    }
    return _handOver(program, token);
  }

  String _fromVariable(String variable) {
    final token = Platform.environment[variable] ?? '';
    if (token.isEmpty) throw _Refused('$variable is empty');
    return token;
  }

  Future<String> _fromTerminal(String forge) async {
    final token = await _ask("Organization owner's admin token for $forge (Administration: write): ");
    if (token == null || token.isEmpty) throw const _Refused('No token was typed');
    return token;
  }

  Future<String> _fromKeepassxc(String file) async {
    final ProgramPlace place;
    try {
      place = keepassxc();
      if (!place.isThere) {
        throw _Refused(
          "KeePassXC's command line is not at ${place.program}, so $file cannot be opened",
          help: ' Install KeePassXC there, or give the token by typing it.',
        );
      }
      await place.check();
    } on ProgramRefused catch (refused) {
      throw _Refused("KeePassXC's command line is not used: ${refused.message}");
    }
    final program = place.program;
    // Said before the password is asked, never taken for a wrong one afterwards.
    final starts = await _keepassxc(program, const ['--version'], limit: hostMachineWait(_startLimit));
    if (starts.code != 0) throw _Refused(_didNotStart(starts));
    try {
      await (await File(file).open()).close();
    } on FileSystemException catch (error) {
      throw _Refused('$file cannot be read (${error.osError?.message ?? error.message})');
    }

    final (:master, :entries) = await _opened(program, file);
    if (!const LineSplitter().convert(entries).contains(entry)) {
      throw _Refused('$file has no entry $entry', help: ' Add it in KeePassXC under that name.');
    }
    final read = await _keepassxc(program, ['show', '-s', '-a', 'password', file, entry], master: master);
    if (read.code != 0) throw _Refused('$entry could not be read (${_said(read)})');
    final String value;
    try {
      value = utf8.decode(read.out).replaceFirst(RegExp(r'\r?\n$'), '');
    } on FormatException {
      throw const _Refused('$entry holds no text');
    }
    if (value.isEmpty) throw const _Refused('$entry is empty', help: ' Set its password in KeePassXC.');
    return value;
  }

  /// Asks for the master password until it opens [file], three times at most, and answers it with the file's entries.
  Future<({String master, String entries})> _opened(String program, String file) async {
    for (var attempt = 1; ; attempt++) {
      final master = await _ask('The master password of $file: ');
      if (master == null) throw const _Refused('No master password was typed');
      if (master.isEmpty) throw const _Refused('A master password cannot be empty');
      final listed = await _keepassxc(program, ['ls', '-q', '-R', '-f', file], master: master);
      if (listed.code == 0) return (master: master, entries: utf8.decode(listed.out, allowMalformed: true));
      // 1 is KeePassXC's own refusal; any other end is no answer about the password.
      if (listed.code != 1) throw _Refused('KeePassXC did not open $file (${_said(listed)})');
      if (attempt == _tries) throw _Refused('$file did not open with that password $_tries times (${_said(listed)})');
      _say('$file did not open with that password (${_said(listed)}); type it again.\n');
    }
  }

  String _didNotStart(_Ended ended) => (ended.code & 0xffffffff) == _libraryMissing
      ? "KeePassXC's command line does not start (${_code(ended.code)}): a Windows library is missing; run "
            "vc_redist.x64.exe in KeePassXC's folder"
      : "KeePassXC's command line does not start (${_said(ended)})";

  static String _said(_Ended ended) => ended.words.isEmpty ? _code(ended.code) : ended.words;

  static String _code(int code) => code < 0 && Platform.isWindows
      ? 'exit code $code, ${(code & 0xffffffff).toRadixString(16).toUpperCase()}'
      : 'exit code $code';

  /// Runs KeePassXC's command line, [master] as one line on its standard input alone, for [limit] at most.
  Future<_Ended> _keepassxc(String program, List<String> arguments, {String? master, Duration? limit}) async {
    final process = await _start(program, arguments, more: const {'ENCODING_OVERRIDE': 'UTF-8'});
    final out = process.stdout.fold(<int>[], (all, chunk) => all..addAll(chunk));
    final errors = process.stderr.transform(const Utf8Decoder(allowMalformed: true)).join();
    await _feed(process, master);
    final code = limit == null
        ? await process.exitCode
        : await process.exitCode.timeout(
            limit,
            onTimeout: () {
              process.kill(ProcessSignal.sigkill);
              throw _Refused("KeePassXC's command line gave no answer within ${limit.inSeconds} seconds");
            },
          );
    return (code: code, out: await out, words: _cleaned(_without(master, await errors)));
  }

  /// [words] as one line that no terminal reads as a command.
  static String _cleaned(String words) => [
    for (final line in const LineSplitter().convert(words))
      if (line.replaceAll(SecretsFile.controlCharacters, '').trim() case final said when said.isNotEmpty) said,
  ].join(' ');

  /// [words] without [secret], as it was given and as a program may have cleaned it before it said it.
  static String _without(String? secret, String words) => [
    ?secret,
    if (secret != null) _cleaned(secret),
  ].where((form) => form.isNotEmpty).fold(words, (text, form) => text.replaceAll(form, '[redacted]'));

  Future<int> _handOver(String program, String token) async {
    final [_, ...arguments] = organizationRefreshArguments(
      hostName: request.hostName,
      config: request.config,
      ssh: program,
    );
    final process = await _start(program, arguments);
    // Without its padding, so that the form of a line that goes on after the token is cut out too.
    final cut = [base64.encode(utf8.encode(token)).replaceAll('=', ''), token];
    final shown = Future.wait([_show(process.stdout, cut), _show(process.stderr, cut)]);
    _sent = true;
    await _feed(process, token);
    final code = await process.exitCode;
    await shown;
    // Dart names a signal by a negative code, which no exit code can carry.
    return code < 0 && !Platform.isWindows ? 128 - code : code;
  }

  Future<void> _show(Stream<List<int>> lines, List<String> cut) =>
      lines.transform(const Utf8Decoder(allowMalformed: true)).transform(const LineSplitter()).forEach((line) {
        if (_stopped) return;
        stdout.writeln(cut.fold<String>(line, (text, secret) => text.replaceAll(secret, '[redacted]')));
      });

  /// Starts [program] without the variable the token came in, so that nothing started here inherits it.
  Future<Process> _start(String program, List<String> arguments, {Map<String, String> more = const {}}) async {
    if (_stopped) throw const _Refused('Interrupted');
    final environment = {...Platform.environment, ...more};
    if (request.token case EnvironmentCentralToken(:final variable)) environment.remove(variable);
    try {
      return await (_running = Process.start(
        program,
        arguments,
        environment: environment,
        includeParentEnvironment: false,
      ));
    } on ProcessException catch (error) {
      throw _Refused('$program does not start (${error.message})');
    }
  }

  static Future<void> _feed(Process process, String? line) async {
    try {
      if (line != null) process.stdin.add(utf8.encode('$line\n'));
      await process.stdin.close();
    } on IOException {
      // It ended before it read; its exit code and words say why.
    }
  }

  /// Asks with [prompt] and answers the line typed, or null where the input ended before one was complete.
  Future<String?> _ask(String prompt) async {
    _say(prompt);
    final line = await _line();
    // The person's own line end is not echoed either.
    _say('\n');
    if (line == null) return null;
    try {
      return utf8.decode(line);
    } on FormatException {
      throw const _Refused('What was typed is no UTF-8 text');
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

  void _say(String words) {
    if (!_stopped) stderr.write(words);
  }
}

/// What a run of KeePassXC's command line came to; its words never hold the master password.
typedef _Ended = ({int code, List<int> out, String words});

/// Nothing is sent, with why; never the value that was wrong.
class _Refused implements Exception {
  const _Refused(this.words, {this.help = ''});

  final String words;

  /// What helps, as a sentence after it, or empty.
  final String help;
}
