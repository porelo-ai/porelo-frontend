import 'dart:async';
import 'dart:io';

import 'package:porelo_frontend/src/app/desk.dart';

import '../wire/limit_factors.dart';
import 'host_key_scan.dart';
import 'machines.dart';
import 'owned_process.dart';
import 'shown_text.dart' show oneLineShown;

/// Runs a program and answers what it printed, the way [Process.run] does, with optional input.
typedef RunWith = Future<ProcessResult> Function(List<String> command, {String? input});

/// What is known about a machine's host key before anything logs in.
class HostKeyCheck {
  /// Constructor taking what was found.
  const HostKeyCheck({
    required this.destination,
    required this.host,
    required this.known,
    this.scanned = const <String>[],
    this.fingerprints = const <String>[],
    this.problem,
    this.changed = false,
    this.knownIn = const <String>[],
    this.writeTo = '',
    this.pinnedByHost = false,
    this.replaces = const <String, List<String>>{},
  });

  /// What was asked about: `user@host`, a host, or an alias from `~/.ssh/config`.
  final String destination;

  /// The host as `known_hosts` names it: `host`, or `[host]:port` off port 22.
  final String host;

  /// Whether `known_hosts` already holds a key for it.
  final bool known;

  /// The keys the host offered, as `ssh-keyscan` printed them, ready to append.
  final List<String> scanned;

  /// What the person compares: one line per key, with its type and SHA256 fingerprint.
  final List<String> fingerprints;

  /// Where the machine itself keeps the key shown, for a person to compare it on its console.
  String get keyFile {
    final kind = const {
      'ed25519': 'ssh-ed25519',
      'ecdsa': 'ecdsa-',
      'rsa': 'ssh-rsa',
    }.entries.where((each) => scanned.any((line) => line.contains(' ${each.value}'))).firstOrNull;
    return '/etc/ssh/ssh_host_${kind?.key ?? 'ed25519'}_key.pub';
  }

  /// Why nothing could be found, in words, or null.
  final String? problem;

  /// Whether a key *is* known for this host, and it is not one the host now shows: an
  /// address given to a new machine, or somebody in the middle. Never decided here.
  final bool changed;

  /// The `known_hosts` files that hold the old key, to take it out of when a person replaces it.
  final List<String> knownIn;

  /// The first file ssh reads for this host, where a trusted key is written; empty for the default.
  final String writeTo;

  /// The lines of the old key by the file that holds them, which accepting this one takes out.
  final Map<String, List<String>> replaces;

  /// Only host setup can pin the key for this destination.
  final bool pinnedByHost;
}

/// A server's address that the person's own `known_hosts` holds with another key than the one now compared: what an
/// address given again to a new server looks like, and what a man in the middle looks like too.
class KnownWithAnother {
  /// Keeps where and what.
  const KnownWithAnother({required this.host, required this.files, required this.fingerprints});

  /// The host as `known_hosts` names it.
  final String host;

  /// The files that hold the other key.
  final List<String> files;

  /// The other key's fingerprints, one line each, as `ssh-keygen -l` prints them.
  final List<String> fingerprints;
}

/// Confirming a machine's host key before the first login, **never silently**.
///
/// Every connection here runs with `BatchMode=yes`, so an unknown host key is a failure rather than
/// a prompt — and accepting it blind would be the one step a man in the middle needs. So the key
/// is fetched, its fingerprints are shown, and only a person's yes writes it to `known_hosts`.
abstract interface class HostKeys {
  /// What is known about [destination]'s host key, fetching the keys it offers when none is known.
  Future<HostKeyCheck> check(String destination);

  /// Writes the keys a person accepted to `known_hosts`.
  Future<void> accept(HostKeyCheck check);

  /// Takes the keys that [accept] wrote for [check] out again, and puts back what they replaced.
  Future<void> drop(HostKeyCheck check);
}

/// Why the interface cannot accept another key for a managed host.
const String hostKeyPinRefusal = 'Only porelo-host can pin this server key. Run porelo-host up again.';

/// Why a server of the organization is not connected to where it answers with another host key than its card names.
const String cardKeyRefusal =
    'This server answers with another host key than its card names, so the window did not connect. If the key was '
    'changed on purpose, a Machine Admin files the new one with "Change address and key…". If nobody changed it, do not '
    'connect, and ask who looks after the server.';

/// Checks a fleet destination without offering another trust policy for managed hosts.
extension MachineHostKeys on HostKeys {
  /// A host key is pinned by `porelo-host`, never by the interface.
  Future<HostKeyCheck> checkMachine(Machine machine) async {
    if (machine.kind == 'host') {
      return HostKeyCheck(
        destination: machine.host,
        host: machine.host,
        known: false,
        pinnedByHost: true,
        problem: hostKeyPinRefusal,
      );
    }
    return check(machine.host);
  }
}

/// Host keys through OpenSSH's own tools, so an alias, a port or a `known_hosts` elsewhere in the
/// person's ssh config is honored exactly as `ssh` itself will honor it.
class SshHostKeys implements HostKeys {
  /// Constructor, optionally with what runs a program, whose home `~/.ssh` is in, and the desk.
  SshHostKeys({RunWith? run, String? home, Desk? on})
    : _execute = run ?? runBounded,
      _desk = on ?? desk,
      _paths = home == null
          ? on ?? desk
          : Desk.of((on ?? desk).isWindows ? 'windows' : 'linux', {
              ...(on ?? desk).environment,
              (on ?? desk).isWindows ? 'USERPROFILE' : 'HOME': home,
            });

  final RunWith _execute;
  final Desk _desk;
  final Desk _paths;

  String get _home => _paths.home;

  Future<ProcessResult> _run(List<String> command, {String? input}) => _execute(<String>[
    const <String>{'ssh', 'ssh-keygen'}.contains(command.first) ? openSsh(command.first, on: _desk) : command.first,
    ...command.skip(1),
  ], input: input);

  /// Keeps [path] to its owner, through [_run] so a test sees it.
  Future<void> _keepPrivate(String path, {bool directory = false}) async {
    final command = _desk.privateCommand(path, directory: directory);
    if (command != null) await _run(command);
  }

  /// Runs [command] and ends it at [limit]: a server that falls silent once it showed its key holds `ssh` without end.
  static Future<ProcessResult> runBounded(
    List<String> command, {
    String? input,
    Duration limit = const Duration(minutes: 1),
  }) async {
    final process = await Process.start(command.first, command.sublist(1));
    const said = SystemEncoding();
    final out = process.stdout.transform(said.decoder).join();
    final err = process.stderr.transform(said.decoder).join();
    try {
      if (input != null) process.stdin.write(input);
      await process.stdin.close();
    } on SocketException {
      // The program ended before taking all of it; its exit code and its words say why.
    }
    final int code;
    try {
      code = await process.exitCode.timeout(machineWait(limit));
    } on TimeoutException {
      await stopOwnedProcess(process);
      return ProcessResult(process.pid, 124, '', 'no answer in time');
    }
    return ProcessResult(process.pid, code, await out, await err);
  }

  @override
  Future<HostKeyCheck> check(String destination) async {
    // What ssh will actually connect to: the alias resolved, the port, and where it looks.
    final config = await _run(<String>['ssh', '-G', '--', destination]);
    if (config.exitCode != 0) {
      return HostKeyCheck(
        destination: destination,
        host: destination,
        known: false,
        problem:
            'ssh could not read its configuration for $destination: '
            '${'${config.stderr}'.trim()}',
      );
    }
    final settings = <String, String>{};
    for (final line in '${config.stdout}'.split('\n')) {
      final space = line.indexOf(' ');
      if (space > 0) settings.putIfAbsent(line.substring(0, space), () => line.substring(space + 1));
    }
    final hostname = settings['hostname'] ?? destination;
    final port = settings['port'] ?? '22';
    final host = port == '22' ? hostname : '[$hostname]:$port';
    final files = _knownHostsFiles(settings);
    // What is known for it, as (type, key) pairs, and where.
    final known = <String>{};
    final knownIn = <String>[];
    // A marked line names an authority or a revoked key, not one the machine shows.
    final shownBefore = <String>{};
    final replaces = <String, List<String>>{};
    for (final file in files) {
      final found = await _run(<String>['ssh-keygen', '-F', host, '-f', file]);
      if (found.exitCode != 0) continue;
      knownIn.add(file);
      for (final line in '${found.stdout}'.split('\n')) {
        if (line.trim().isEmpty || line.startsWith('#')) continue;
        known.add(_keyOf(line));
        if (line.startsWith('@')) continue;
        shownBefore.add(_keyOf(line));
        (replaces[file] ??= []).add(line.trim());
      }
    }
    final scan = await scanHostKeys(
      (program, arguments) async {
        final ran = await _execute([program, ...arguments]);
        return (code: ran.exitCode, out: '${ran.stdout}', err: '${ran.stderr}');
      },
      hostname,
      port: port,
      seconds: 10,
      known: shownBefore,
      allowed: {...?settings['hostkeyalgorithms']?.split(',')},
      hashed: true,
      on: _desk,
    );
    final scanned = <String>[
      for (final line in scan.out.split('\n'))
        if (line.trim().isNotEmpty && !line.startsWith('#')) line.trim(),
    ];
    if (knownIn.isNotEmpty && scanned.any((line) => known.contains(_keyOf(line)))) {
      return HostKeyCheck(destination: destination, host: host, known: true);
    }
    if (scanned.isEmpty) {
      final program = _desk.isWindows ? 'ssh' : 'ssh-keyscan';
      final said = scan.err.split('\n').where((line) => line.trim().isNotEmpty && !line.startsWith('#')).lastOrNull;
      return HostKeyCheck(
        destination: destination,
        host: host,
        known: false,
        problem: said == null
            ? 'No SSH host key came back from $host. Is it reachable, and is ssh running there?'
            : 'No SSH host key came back from $host. $program said: ${oneLineShown(said.trim(), most: 200)}',
      );
    }
    final printed = await _run(<String>['ssh-keygen', '-l', '-f', '-'], input: '${scanned.join('\n')}\n');
    return HostKeyCheck(
      destination: destination,
      host: host,
      known: false,
      changed: knownIn.isNotEmpty,
      knownIn: knownIn,
      writeTo: files.first,
      replaces: replaces,
      scanned: scanned,
      fingerprints: <String>[
        for (final line in '${printed.stdout}'.split('\n'))
          if (line.trim().isNotEmpty) line.trim(),
      ],
    );
  }

  /// The `known_hosts` files [settings], as `ssh -G` printed them, name. It prints no quotes around a path with a blank,
  /// so another file begins only where a whole path does: at a `/`, a `~`, a drive or a Windows share.
  List<String> _knownHostsFiles(Map<String, String> settings) => <String>[
    // `ssh -G` expands a home it knows, but nothing here runs a shell to expand one it left.
    for (final named in (settings['userknownhostsfile'] ?? '~/.ssh/known_hosts').split(
      RegExp(r' (?=/|~|[A-Za-z]:[/\\]|\\\\)'),
    ))
      _paths.expandHome(named),
  ];

  /// Whether the person's own `known_hosts` holds exactly [key] for [address].
  Future<bool> holds(String address, String key) async {
    final (:host, :files) = await _knownAs(address) ?? (host: '', files: const <String>[]);
    for (final file in files) {
      final found = await _run(<String>['ssh-keygen', '-F', host, '-f', file]);
      if (found.exitCode != 0) continue;
      for (final line in '${found.stdout}'.split('\n')) {
        // A marked line names an authority or a revoked key, not one the machine shows.
        if (line.trim().isEmpty || line.startsWith('#') || line.startsWith('@')) continue;
        if (_keyOf(line) == _keyOf('x ${key.trim()}')) return true;
      }
    }
    return false;
  }

  /// What `known_hosts` calls [address], and the files it is looked up in; null where ssh does not say.
  Future<({String host, List<String> files})?> _knownAs(String address) async {
    final config = await _run(<String>['ssh', '-G', '--', address]);
    if (config.exitCode != 0) return null;
    final settings = <String, String>{};
    for (final line in '${config.stdout}'.split('\n')) {
      final space = line.indexOf(' ');
      if (space > 0) settings.putIfAbsent(line.substring(0, space), () => line.substring(space + 1));
    }
    final hostname = settings['hostname'] ?? address;
    final port = settings['port'] ?? '22';
    return (host: port == '22' ? hostname : '[$hostname]:$port', files: _knownHostsFiles(settings));
  }

  /// Finds what the person's own `known_hosts` holds for [address] that is not [key]; null where it holds nothing
  /// else.
  Future<KnownWithAnother?> knownWithAnother(String address, String key) async {
    final known = await _knownAs(address);
    if (known == null) return null;
    final (:host, :files) = known;
    final compared = _keyOf('x ${key.trim()}');
    // A key of another type, such as the same server's RSA key, is no sign of another server.
    final type = compared.split(' ').first;
    final others = <String>[];
    final knownIn = <String>[];
    for (final file in files) {
      final found = await _run(<String>['ssh-keygen', '-F', host, '-f', file]);
      if (found.exitCode != 0) continue;
      final lines = [
        for (final line in '${found.stdout}'.split('\n'))
          if (line.trim().isNotEmpty &&
              !line.startsWith('#') &&
              _keyOf(line).split(' ').first == type &&
              _keyOf(line) != compared)
            line.trim(),
      ];
      if (lines.isEmpty) continue;
      knownIn.add(file);
      others.addAll(lines);
    }
    if (others.isEmpty) return null;
    final printed = await _run(<String>['ssh-keygen', '-l', '-f', '-'], input: '${others.join('\n')}\n');
    return KnownWithAnother(
      host: host,
      files: knownIn,
      fingerprints: <String>[
        for (final line in '${printed.stdout}'.split('\n'))
          if (line.trim().isNotEmpty) line.trim(),
      ],
    );
  }

  /// Takes the other key out of every file that held it, once the person compared the new one.
  Future<void> forget(KnownWithAnother known) async {
    for (final file in known.files) {
      final removed = await _run(<String>['ssh-keygen', '-R', known.host, '-f', file]);
      if (removed.exitCode != 0) {
        throw StateError(
          'The old key for ${known.host} could not be taken out of $file: ${'${removed.stderr}'.trim()}',
        );
      }
    }
  }

  /// The type and the key of a `known_hosts` or `ssh-keyscan` line, whatever names the host.
  static String _keyOf(String line) {
    final fields = line.trim().split(RegExp(r'\s+'));
    final start = fields.first.startsWith('@') ? 2 : 1;
    return fields.length > start + 1 ? '${fields[start]} ${fields[start + 1]}' : line.trim();
  }

  @override
  Future<void> accept(HostKeyCheck check) async {
    if (check.pinnedByHost) throw StateError(check.problem!);
    // A replaced key goes, in every file that held it, before the one the person trusted is added:
    // ssh reads the first match, and an old line left in place would go on refusing.
    for (final file in check.knownIn) {
      await _run(<String>['ssh-keygen', '-R', check.host, '-f', file]);
    }
    // Where ssh will look first, which is ~/.ssh/known_hosts unless its configuration says otherwise.
    final file = _writtenTo(check);
    final directory = file.parent;
    if (!directory.existsSync()) {
      directory.createSync(recursive: true);
      await _keepPrivate(directory.path, directory: true);
    }
    final existed = file.existsSync();
    file.writeAsStringSync('${check.scanned.join('\n')}\n', mode: FileMode.append, flush: true);
    if (!existed) await _keepPrivate(file.path);
  }

  File _writtenTo(HostKeyCheck check) => File(check.writeTo.isEmpty ? '$_home/.ssh/known_hosts' : check.writeTo);

  @override
  Future<void> drop(HostKeyCheck check) async {
    final file = _writtenTo(check);
    if (file.existsSync()) {
      final lines = file.readAsStringSync().split('\n');
      for (final written in check.scanned) {
        final at = lines.lastIndexOf(written);
        if (at >= 0) lines.removeAt(at);
      }
      file.writeAsStringSync(lines.join('\n'), flush: true);
    }
    for (final MapEntry(key: path, value: lines) in check.replaces.entries) {
      File(path).writeAsStringSync('${lines.join('\n')}\n', mode: FileMode.append, flush: true);
    }
  }
}
