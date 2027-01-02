import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'command_options.dart';
import 'host_card_ssh.dart' show HostCardSsh;
import 'host_file_name.dart' show HostFilesRefused;
import 'host_record.dart' show checkHostName;
import 'keepassxc_file.dart';
import 'person_terminal.dart';
import 'program_place.dart';
import 'project_transfer.dart' show organizationRefreshArguments;
import 'secrets_file.dart';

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
    final given = readOptions('give-token', arguments, const {
      '--host-name',
      '--ssh-config',
      '--typed',
      '--variable',
      '--keepassxc',
    });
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

  late final PersonTerminal _terminal = PersonTerminal(
    withheldVariable: switch (request.token) {
      EnvironmentCentralToken(:final variable) => variable,
      _ => null,
    },
  );
  bool _sent = false;

  /// Runs to its end and answers the exit code: the host's own once the token was sent.
  Future<int> run() => _terminal.run(
    _give,
    interrupted: () => _sent
        ? 'Interrupted after the token was sent; what ${request.hostName} did with it is not known.'
        : 'Interrupted; nothing was sent.',
    ending: () => '; nothing was sent',
  );

  Future<int> _give() async {
    final program = _terminal.ssh(ssh);
    final token = switch (request.token) {
      final SecretsFile source => await _fromKeepassxc(source.file),
      final EnvironmentCentralToken source => _fromVariable(source.variable),
      final TypedCentralToken source => await _fromTerminal(source.forge),
    };
    if (token.contains(RegExp(r'\s')) || token.contains(SecretsFile.controlCharacters)) {
      throw const CommandRefused('The token must be one line without spaces or control characters');
    }
    return _handOver(program, token);
  }

  String _fromVariable(String variable) {
    final token = Platform.environment[variable] ?? '';
    if (token.isEmpty) throw CommandRefused('$variable is empty');
    return token;
  }

  Future<String> _fromTerminal(String forge) async {
    final token = await _terminal.ask("Organization owner's admin token for $forge (Administration: write): ");
    if (token == null || token.isEmpty) throw const CommandRefused('No token was typed');
    return token;
  }

  Future<String> _fromKeepassxc(String file) async {
    final opened = KeepassxcFile(file, terminal: _terminal, place: keepassxc);
    await opened.check(instead: ', or give the token by typing it');
    await opened.open();
    if (!opened.has(entry)) {
      throw CommandRefused('$file has no entry $entry', help: ' Add it in KeePassXC under that name.');
    }
    return await opened.read(entry) ??
        (throw const CommandRefused('$entry is empty', help: ' Set its password in KeePassXC.'));
  }

  Future<int> _handOver(String program, String token) async {
    final [_, ...arguments] = organizationRefreshArguments(
      hostName: request.hostName,
      config: request.config,
      ssh: program,
    );
    final process = await _terminal.start(program, arguments);
    // Without its padding, so that the form of a line that goes on after the token is cut out too.
    final cut = [base64.encode(utf8.encode(token)).replaceAll('=', ''), token];
    final shown = Future.wait([_show(process.stdout, cut), _show(process.stderr, cut)]);
    _sent = true;
    await PersonTerminal.feed(process, [token]);
    final code = await _terminal.ended(process);
    await shown;
    // Dart names a signal by a negative code, which no exit code can carry.
    return code < 0 && !Platform.isWindows ? 128 - code : code;
  }

  Future<void> _show(Stream<List<int>> lines, List<String> cut) =>
      lines.transform(const Utf8Decoder(allowMalformed: true)).transform(const LineSplitter()).forEach((line) {
        if (_terminal.stopped) return;
        stdout.writeln(cut.fold<String>(line, (text, secret) => text.replaceAll(secret, '[redacted]')));
      });
}
