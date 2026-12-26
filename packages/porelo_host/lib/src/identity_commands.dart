import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'brought_identity.dart';
import 'carried_identity.dart';
import 'command_options.dart';
import 'ed25519_key.dart';
import 'host_card_ssh.dart' show HostCardSsh;
import 'host_file_name.dart' show HostFilesRefused;
import 'host_file_writer.dart';
import 'host_files.dart' show HostFiles;
import 'host_record.dart';
import 'identity_on_server.dart';
import 'keepassxc_file.dart';
import 'limit_factors.dart' show hostMachineWait;
import 'person_terminal.dart';
import 'program_place.dart';
import 'project_transfer.dart' show rootHostCommandArguments;
import 'recovery_code.dart';
import 'remote.dart';
import 'secrets_file.dart';
import 'server_contract.dart' show HostPreparationSettings;
import 'steps.dart' show Exit;

/// The group of a KeePassXC file that holds the identities, one entry for each host.
const _group = 'porelo-host';

const _limit = Duration(seconds: 30);

/// A command that keeps a server's identity outside of it, or brings one back.
///
/// No key, code or password stands in an argument, in a file of its own on this computer or in its words but the code it
/// is asked to show, and none of a server's error words are said: a failing server could have put a key into them.
sealed class IdentityCommand {
  IdentityCommand._(this.hostName, this.ssh, this.keepassxc) {
    checkHostName(hostName);
  }

  /// Reads the command line [arguments], its verb first; a test names stand-ins for [ssh] and [keepassxc].
  ///
  /// Throws a [FormatException] or a [HostFilesRefused] that repeats no value.
  factory IdentityCommand.parse(
    List<String> arguments, {
    Map<String, String>? environment,
    String? ssh,
    ProgramPlace Function() keepassxc = ProgramPlace.keepassxc,
  }) {
    final [verb, ...options] = arguments;
    if (verb == 'bring-identity') return _bringing(options, ssh, keepassxc);
    final keeps = verb == 'keep-identity';
    final given = readOptions(verb, options, {'--host-name', '--ssh-config', '--card-key', if (keeps) '--keepassxc'});
    String needed(String name) => _needed(verb, given, name);
    final hostName = needed('--host-name');
    final config = needed('--ssh-config');
    final cardKey = checkedEd25519(needed('--card-key'));
    checkHostName(hostName);
    HostCardSsh.checkConfigPath(hostName, config, environment: environment, windows: Platform.isWindows);
    return keeps
        ? KeepIdentity._(hostName, config, cardKey, SecretsFile(needed('--keepassxc')).file, ssh, keepassxc)
        : ShowCode._(hostName, config, cardKey, ssh, keepassxc);
  }

  static IdentityCommand _bringing(List<String> options, String? ssh, ProgramPlace Function() keepassxc) {
    const verb = 'bring-identity';
    final given = readOptions(
      verb,
      options,
      const {'--host-name', '--address', '--host-key', '--public-key', '--card-key', '--keepassxc', '--remove'},
      flags: const {'--code'},
    );
    String needed(String name) => _needed(verb, given, name);
    final hostName = needed('--host-name');
    final server = _Server(
      hostName: hostName,
      address: needed('--address'),
      hostKey: needed('--host-key'),
      publicKey: needed('--public-key'),
    );
    if (const ['--keepassxc', '--code', '--remove'].where(given.containsKey).length != 1) {
      throw const FormatException('$verb needs one of --keepassxc, --code or --remove');
    }
    if (given['--remove'] case final digest?) {
      if (given.containsKey('--card-key')) throw const FormatException('--card-key does not go with --remove');
      if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(digest)) throw const FormatException('--remove needs a SHA-256');
      return RemoveIdentity._(hostName, server, digest, ssh, keepassxc);
    }
    final file = given['--keepassxc'];
    return BringIdentity._(
      hostName,
      server,
      checkedEd25519(needed('--card-key')),
      file == null ? null : SecretsFile(file).file,
      ssh,
      keepassxc,
    );
  }

  static String _needed(String verb, Map<String, String> given, String name) =>
      given[name] ?? (throw FormatException('$verb needs $name'));

  /// The verbs of these commands.
  static const verbs = {'keep-identity', 'show-code', 'bring-identity'};

  /// The host whose identity it is.
  final String hostName;

  /// The ssh that is started, or null for the system's own.
  final String? ssh;

  /// Where KeePassXC's command line lies.
  final ProgramPlace Function() keepassxc;

  final PersonTerminal _terminal = PersonTerminal();

  String get _entry => '$_group/$hostName';

  /// Runs to its end and answers the exit code.
  Future<int> run();

  Future<KeepassxcFile> _checked(String file, {String instead = ''}) async {
    final opened = KeepassxcFile(file, terminal: _terminal, place: keepassxc);
    await opened.check(instead: instead);
    return opened;
  }

  /// Reads the identity from the running server by its pinned [config]; its host key must be [cardKey].
  Future<(CarriedIdentity, Ed25519Key)> _fromServer(String config, String cardKey) async {
    final [program, ...arguments] = rootHostCommandArguments(
      'identity export',
      hostName: hostName,
      config: config,
      ssh: _terminal.ssh(ssh),
    );
    final process = await _terminal.start(program, arguments);
    final said = StringBuffer();
    final errors = process.stderr.transform(const Utf8Decoder(allowMalformed: true)).forEach((words) {
      if (said.length < 4096) said.write(words);
    });
    final out = <int>[];
    final read = process.stdout.forEach((chunk) {
      if (out.length > CarriedIdentity.most) return;
      out.addAll(chunk);
      if (out.length > CarriedIdentity.most) process.kill(ProcessSignal.sigkill);
    });
    final limit = hostMachineWait(_limit);
    final int code;
    try {
      await PersonTerminal.feed(process, const []);
      await Future.wait([read, errors]).timeout(limit);
      code = await process.exitCode.timeout(limit);
    } on TimeoutException {
      process.kill(ProcessSignal.sigkill);
      throw CommandRefused('$hostName gave no answer within ${limit.inSeconds} seconds', code: Exit.unreachable);
    }
    if (out.length > CarriedIdentity.most) throw CommandRefused('$hostName answered more than an identity can be');
    if (code == 255) {
      throw CommandRefused(
        '$hostName could not be asked: ${sshReachedNothing(RemoteResult(code, '$said'))}',
        code: Exit.unreachable,
      );
    }
    if (code == 127) throw CommandRefused('porelo-host is not installed on $hostName');
    if (code != 0) {
      throw CommandRefused(
        '$hostName did not give its identity (exit code $code); its words are not shown, as they could hold a key',
      );
    }
    return _proven(out, cardKey, from: hostName);
  }

  /// The identity of this host in [bytes] with its host key, whose public half, worked out of the private one, must be
  /// [cardKey]; [from] is who gave it.
  Future<(CarriedIdentity, Ed25519Key)> _proven(List<int> bytes, String cardKey, {required String from}) async {
    final CarriedIdentity identity;
    final Ed25519Key key;
    try {
      // On one line, as an entry's password is one.
      identity = CarriedIdentity.read(utf8.encode(jsonEncode(jsonDecode(utf8.decode(bytes)))), host: hostName);
      final keys = (jsonDecode(identity.text) as Map<String, Object?>)['ssh_host_keys']! as List<Object?>;
      final private = keys.cast<Map<String, Object?>>().firstWhere((each) => each['type'] == 'ed25519')['private'];
      if (private is! String) throw const FormatException();
      key = await Ed25519Key.read(private);
      if (key.publicLine != identity.ed25519) throw const FormatException();
    } on FormatException {
      throw CommandRefused('$from gave something that is not the identity of $hostName');
    }
    if (key.publicLine != cardKey) {
      throw CommandRefused("$from gave another SSH host key than the one $hostName's card names");
    }
    return (identity, key);
  }
}

/// `keep-identity`: keeps the identity of a running server in the person's KeePassXC file.
final class KeepIdentity extends IdentityCommand {
  KeepIdentity._(super.hostName, this.config, this.cardKey, this.file, super.ssh, super.keepassxc) : super._();

  /// The SSH config that pins the server.
  final String config;

  /// The host key the server's card names.
  final String cardKey;

  /// The KeePassXC file.
  final String file;

  bool _writing = false;

  @override
  Future<int> run() => _terminal.run(
    _keep,
    interrupted: () => _writing
        ? 'Interrupted while $file was written; keep the identity again to be sure of it.'
        : 'Interrupted; nothing was kept.',
    ending: () => _writing ? '' : '; nothing was kept',
  );

  Future<int> _keep() async {
    final opened = await _checked(file);
    final (identity, _) = await _fromServer(config, cardKey);
    await opened.open();
    if (opened.has(_entry) && !await _isThisServers(opened)) {
      final answer = await _terminal.ask(
        '$_entry in $file is not the identity of this server. Replacing it loses what it holds. '
        'Type yes to replace it: ',
        shown: true,
      );
      if (answer?.trim().toLowerCase() != 'yes') throw CommandRefused('$_entry was not replaced');
    }
    _writing = true;
    await opened.write(_group, hostName, identity.text);
    _terminal.say('The identity of $hostName is kept in $file as $_entry.\n');
    return Exit.done;
  }

  /// Whether the entry holds an identity of this server: one with its host key, whatever else changed.
  Future<bool> _isThisServers(KeepassxcFile opened) async {
    try {
      return CarriedIdentity.read(utf8.encode(await opened.read(_entry) ?? ''), host: hostName).ed25519 == cardKey;
    } on FormatException {
      return false;
    }
  }
}

/// `show-code`: shows the recovery code of a running server, to be written down by hand.
final class ShowCode extends IdentityCommand {
  ShowCode._(super.hostName, this.config, this.cardKey, super.ssh, super.keepassxc) : super._();

  /// The SSH config that pins the server.
  final String config;

  /// The host key the server's card names.
  final String cardKey;

  bool _shown = false;

  @override
  Future<int> run() => _terminal.run(
    _show,
    interrupted: () => _shown ? 'Interrupted.' : 'Interrupted; no code was shown.',
    ending: () => '; no code was shown',
  );

  Future<int> _show() async {
    final (_, key) = await _fromServer(config, cardKey);
    final groups = RecoveryCode.of(key.seed);
    String column(int index) => '${'${index + 1}'.padLeft(2)}  ${groups[index]}';
    const left = (RecoveryCode.groups + 1) ~/ 2;
    final rows = [
      for (var row = 0; row < left; row++)
        [column(row), if (row + left < RecoveryCode.groups) column(row + left)].join('    '),
    ];
    _shown = true;
    _terminal.say('$hostName, ${DateTime.now().toUtc().toIso8601String().substring(0, 10)}\n\n${rows.join('\n')}\n\n');
    await _terminal.ask('Written down? Press Enter. ');
    return Exit.done;
  }
}

/// A new server, reached as root by the person's one key and the one host key the person confirmed.
class _Server {
  _Server({required String hostName, required this.address, required this.hostKey, required this.publicKey}) {
    PreparedHost.read({
      'name': hostName,
      'address': address,
      'ssh_port': 22,
      'ssh_host_key': hostKey,
      'services': const HostPreparationSettings().localServices,
    });
    try {
      HostFiles.signingFingerprint(publicKey);
    } on HostFilesRefused catch (error) {
      throw FormatException(error.message);
    }
  }

  final String address;
  final String hostKey;
  final String publicKey;

  /// Runs [action] with a way to run a command there by [program]; its known_hosts goes with it.
  Future<T> reached<T>(String program, Future<T> Function(_RunThere run) action) async {
    final pinned = await HostFileWriter().createPrivateTemporary(Directory.systemTemp, prefix: 'porelo-identity-');
    try {
      final ssh = OpenSsh(
        knownHosts: File('${pinned.path}${Platform.pathSeparator}known_hosts'),
        identity: '',
        agentOnly: true,
        agentPublicKey: publicKey,
        start: (_, arguments) => Process.start(program, arguments),
        deadline: hostMachineWait(_limit),
      );
      await ssh.trust(address, hostKey);
      return await action((command, {input}) async {
        try {
          return await ssh.run(address, 'root', command, input: input);
        } on RemoteNotStarted {
          throw CommandRefused('$program does not start');
        }
      });
    } finally {
      await pinned.delete(recursive: true);
    }
  }
}

typedef _RunThere = Future<RemoteResult> Function(String command, {String? input});

/// `bring-identity`: puts the identity of a lost server on the new one that is to be set up as it.
final class BringIdentity extends IdentityCommand {
  BringIdentity._(super.hostName, this._server, this.cardKey, this.file, super.ssh, super.keepassxc) : super._();

  final _Server _server;

  /// The host key the lost server's card names.
  final String cardKey;

  /// The KeePassXC file that keeps the identity, or null where the recovery code is typed.
  final String? file;

  bool _sent = false;
  bool _left = false;

  @override
  Future<int> run() => _terminal.run(
    _bring,
    interrupted: () => !_sent
        ? 'Interrupted; nothing was sent.'
        : _left
        ? 'Interrupted. $identityMayBeLeft'
        : 'Interrupted; no identity was left on the server.',
    ending: () => _sent ? '' : '; nothing was sent',
  );

  Future<int> _bring() async {
    final program = _terminal.ssh(ssh);
    final identity = switch (file) {
      final file? => await _fromKeepassxc(file),
      null => await _fromCode(),
    };
    await _terminal.unbroken(() => _server.reached(program, (run) => _put(run, identity)));
    return Exit.done;
  }

  Future<CarriedIdentity> _fromKeepassxc(String file) async {
    final opened = await _checked(file, instead: ', or type the recovery code');
    await opened.open();
    if (!opened.has(_entry)) throw CommandRefused('$file has no entry $_entry');
    final kept = await opened.read(_entry);
    if (kept == null) throw CommandRefused('$_entry is empty');
    final (identity, _) = await _proven(utf8.encode(kept), cardKey, from: _entry);
    return identity;
  }

  /// Asks for the code and makes the smallest identity a server's import takes from its key.
  Future<CarriedIdentity> _fromCode() async {
    final typed = <String>[];
    while (typed.length < RecoveryCode.groups) {
      final number = typed.length + 1;
      final group = await _terminal.ask('Group ${'$number'.padLeft(2)} of ${RecoveryCode.groups}: ', shown: true);
      if (group == null) throw const CommandRefused('The recovery code was not typed to its end');
      if (RecoveryCode.checks(number, group)) {
        typed.add(group);
      } else {
        _terminal.say('Group $number does not check. Look at the paper and type it again.\n');
      }
    }
    final seed = RecoveryCode.read(typed);
    final key = seed == null ? null : await Ed25519Key.fromSeed(seed);
    if (key == null || key.publicLine != cardKey) {
      throw CommandRefused("That is not the recovery code of $hostName, as its card names another SSH host key");
    }
    // The import wants the organization's read key; the forge learns this new one when it is given the token.
    final organization = await Ed25519Key.generate();
    Map<String, String> pair(Ed25519Key key) => {'public': key.publicLine, 'private': key.privateText};
    return CarriedIdentity.read(
      utf8.encode(
        jsonEncode({
          'host': hostName,
          'organization': pair(organization),
          'repositories': const <Object>[],
          'ssh_host_keys': [
            {'type': 'ed25519', ...pair(key)},
          ],
        }),
      ),
      host: hostName,
    );
  }

  /// Puts [identity] on the server, or takes it away again and says why it does not lie there.
  Future<void> _put(_RunThere run, CarriedIdentity identity) async {
    final folder = await run(identityFolder);
    if (folder.exitCode == 255) {
      throw CommandRefused('The new server could not be reached: ${sshReachedNothing(folder)}', code: Exit.unreachable);
    }
    if (folder.exitCode != 0) throw const CommandRefused("The setup folder on the server is not root's alone");
    if (_terminal.stopped) return;
    _sent = true;
    final sent = await run(identityInstall(identity.digest), input: identity.text);
    if (sent.exitCode == 0 && !_terminal.stopped) {
      _terminal.settle();
      stdout.writeln(BroughtIdentity(sha256: identity.digest, sshHostKey: identity.ed25519).line);
      return;
    }
    _left = true;
    try {
      _left = (await run(identityRemovalOf(identity.digest))).exitCode != 0;
    } on CommandRefused {
      // It stays said as left.
    }
    throw CommandRefused(
      'The identity did not arrive on the new server as it was sent',
      help: _left ? ' $identityMayBeLeft' : ' No part of it was left there.',
      code: sent.exitCode == 255 ? Exit.unreachable : Exit.refused,
    );
  }
}

/// `bring-identity --remove`: takes away the identity a setup brought and did not use.
final class RemoveIdentity extends IdentityCommand {
  RemoveIdentity._(super.hostName, this._server, this.digest, super.ssh, super.keepassxc) : super._();

  final _Server _server;

  /// The SHA-256 of the identity that goes; another one stays.
  final String digest;

  @override
  Future<int> run() => _terminal.run(
    () async {
      final program = _terminal.ssh(ssh);
      final removed = await _server.reached(program, (run) => run(identityRemovalOf(digest)));
      if (removed.exitCode == 0) return Exit.done;
      final unreached = removed.exitCode == 255;
      throw CommandRefused(
        unreached
            ? 'The new server could not be reached: ${sshReachedNothing(removed)}'
            : 'The identity could not be removed',
        help: ' $identityMayBeLeft',
        code: unreached ? Exit.unreachable : Exit.refused,
      );
    },
    interrupted: () => 'Interrupted. $identityMayBeLeft',
    ending: () => '',
  );
}
