import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:porelo_host/porelo_host.dart' show checkedEd25519, pinnedHostSshPolicy;

import 'machines.dart';
import 'owned_process.dart';
import 'connections.dart';

import 'host_keys.dart';
import 'identity.dart';
import 'run_porelo.dart' show PoreloNotStarted;

import 'package:porelo_frontend/src/app/desk.dart';

import '../wire/limit_factors.dart';

/// The current person's public identity selected by Core for their local SSH agent.
class PersonAgentIdentity {
  /// Holds a public key and its public identity file; no private key is imported.
  const PersonAgentIdentity({required this.publicKey, required this.publicFile});

  /// The person's public Ed25519 key.
  final String publicKey;

  /// The public identity reference used to select the key in the agent.
  final String publicFile;
}

/// Where a machine is reached, and the only host keys it is trusted with.
typedef HostPin = ({String address, List<String> keys});

/// Prepares a machine over SSH with the current person’s identity selected through their agent.
class MachineSetup {
  /// Constructor, optionally with what runs or starts a program, whose home `~/.ssh` is in, and the desk.
  MachineSetup({
    RunWith? run,
    String? home,
    Desk? on,
    Future<Process> Function(String executable, List<String> arguments)? start,
  }) : _run = run ?? _runForReal,
       _start = start ?? Process.start,
       _desk = on ?? desk,
       _home = home ?? (on ?? desk).home;

  /// The person's own key, as [card] names it and their SSH agent holds it, with a file of its public half for ssh to
  /// choose it in the agent by; no private key is made or read here.
  Future<PersonAgentIdentity> identityFromAgent(Future<IdentityCard> Function()? card) async {
    const place = '“My cards & keys”';
    if (card == null) throw const MachineSetupFailed('This window cannot read your card.');
    final IdentityCard mine;
    try {
      mine = await card();
    } on NoIdentity {
      throw const MachineSetupFailed(
        'You have no card on this computer yet. Make it under $place, then use your identity here.',
      );
    } on IdentityRefused catch (refused) {
      throw MachineSetupFailed('${refused.words} $place shows your card.');
    } on PoreloNotStarted catch (failed) {
      throw MachineSetupFailed(failed.words);
    } on Exception {
      throw const MachineSetupFailed('Your card could not be read. Look at it under $place.');
    }
    if (mine.whyKeyUnusable case final why?) throw MachineSetupFailed('$why $place shows whether your key is ready.');
    try {
      checkedEd25519(mine.key);
    } on FormatException {
      throw const MachineSetupFailed('The key of your card is not one that ssh can use here.');
    }
    return PersonAgentIdentity(publicKey: mine.key, publicFile: await _publicFileOf(mine));
  }

  /// Named after the key, so a later key leaves the machines set up with this one as they are.
  Future<String> _publicFileOf(IdentityCard card) async {
    final name = card.fingerprint.replaceFirst('SHA256:', '').replaceAll(RegExp('[^A-Za-z0-9]'), '');
    final file = File('$sshDirectory/porelo-person-${name.length > 16 ? name.substring(0, 16) : name}.pub');
    try {
      if (!file.parent.existsSync()) {
        file.parent.createSync(recursive: true);
        await _keepPrivate(file.parent.path, directory: true);
      }
      file.writeAsStringSync('${card.key}\n', flush: true);
      await _keepPrivate(file.path);
    } on FileSystemException catch (failed) {
      throw MachineSetupFailed('Your public key could not be written to ${file.path}: ${failed.osError?.message}');
    }
    return file.path;
  }

  /// How long one command on a machine may run before it is ended, a setup script's installs included.
  static Duration limit = const Duration(minutes: 20);

  final RunWith _run;
  final Future<Process> Function(String executable, List<String> arguments) _start;
  final Desk _desk;
  final String _home;

  /// Keeps [path] to its owner, through [_run] so a test sees it.
  Future<void> _keepPrivate(String path, {bool directory = false}) async {
    final command = _desk.privateCommand(path, directory: directory);
    if (command != null) await _run(command);
  }

  static Future<ProcessResult> _runForReal(List<String> command, {String? input}) async {
    final process = await Process.start(command.first, command.sublist(1));
    final result = _resultOf(process);
    try {
      if (input != null) process.stdin.write(input);
      await process.stdin.close();
    } on SocketException {
      // The program ended before taking all of it; its exit code and its words say why.
    }
    return result;
  }

  /// Whether [name] can be a package name, so nothing else reaches a root command line.
  static bool isPackageName(String name) => RegExp(r'^[a-z0-9][a-z0-9+.-]*$').hasMatch(name);

  /// What each exit of the setup script means, as Porelo promises them.
  static String whatTheScriptSaid(int exitCode) => switch (exitCode) {
    0 => 'The machine is prepared.',
    2 => 'The setup script did not understand what it was asked.',
    3 => 'The setup script does not take this machine. What it installed before it stopped stays.',
    4 => 'The setup script did not run as root.',
    5 => 'A check failed and the machine is not usable yet; what it said is above.',
    124 => 'The machine gave no answer in time and the setup script was ended; what it said is above.',
    _ => 'The setup script ended with $exitCode.',
  };

  static Future<ProcessResult> _resultOf(Process process, {void Function(String)? onLine}) async {
    final out = StringBuffer();
    final err = StringBuffer();
    Future<void> follow(Stream<List<int>> stream, StringBuffer into) =>
        stream.transform(const SystemEncoding().decoder).transform(const LineSplitter()).forEach((line) {
          into.writeln(line);
          onLine?.call(line);
        });
    final streams = Future.wait(<Future<void>>[follow(process.stdout, out), follow(process.stderr, err)])..ignore();
    final int code;
    try {
      code = await process.exitCode.timeout(machineWait(limit));
    } on TimeoutException {
      await stopOwnedProcess(process).catchError((Object _) {});
      await streams.timeout(const Duration(seconds: 2), onTimeout: () => const <void>[]);
      final bound = machineWait(limit);
      final within = bound.inMinutes >= 1 ? '${bound.inMinutes} minutes' : '${bound.inSeconds} seconds';
      const then = 'Check that this computer still reaches it, then try again.';
      final ended = 'The machine gave no answer within $within and the command was ended. $then';
      err.writeln(ended);
      // A followed run shows it among the lines, where the person reads; the end's sentence points there.
      onLine?.call(ended);
      return ProcessResult(process.pid, 124, '$out', '$err');
    }
    // A child the command left behind may hold its output open; what came until then is its answer.
    await streams.timeout(const Duration(seconds: 2), onTimeout: () => const <void>[]);
    return ProcessResult(process.pid, code, '$out', '$err');
  }

  /// Runs [command] as the work user through the `Host` entry [alias].
  Future<ProcessResult> asUser(String alias, String command) => _run(<String>[
    openSsh('ssh', on: _desk),
    '-n',
    '-o',
    'BatchMode=yes',
    '-o',
    'ForwardAgent=no',
    '-o',
    'ConnectTimeout=${machineSeconds(10)}',
    '--',
    alias,
    command,
  ]);

  /// [asUser], with output followed while the command runs, including its change of phase.
  Future<ProcessResult> asUserLive(String alias, String command, void Function(String) onLine) async {
    final process = await _start(openSsh('ssh', on: _desk), <String>[
      '-n',
      '-o',
      'BatchMode=yes',
      '-o',
      'ForwardAgent=no',
      '-o',
      'ConnectTimeout=${machineSeconds(10)}',
      '--',
      alias,
      command,
    ]);
    return _resultOf(process, onLine: onLine);
  }

  /// Writes [bytes] to [path] as the work user, through the `Host` entry [alias]: base64 on standard input, decoded
  /// there into a file only that user reads. [onProgress] counts source bytes flushed to ssh's pipe.
  Future<ProcessResult> sendToUser(String alias, String path, List<int> bytes, {void Function(int)? onProgress}) async {
    final process = await _start(openSsh('ssh', on: _desk), <String>[
      '-o',
      'BatchMode=yes',
      '-o',
      'ForwardAgent=no',
      '-o',
      'ConnectTimeout=${machineSeconds(10)}',
      '--',
      alias,
      'umask 077 && /usr/bin/base64 -d > ${quoteForAShell(path)}',
    ]);
    final result = _resultOf(process);
    // An ssh that ended early closes the pipe: its exit and its words say why, never the write that found it closed.
    var broken = false;
    unawaited(process.stdin.done.then<void>((_) {}, onError: (Object _) => broken = true));
    try {
      // Full blocks are divisible by three so only the final base64 block has padding.
      const blockSize = 48 * 1024;
      for (var offset = 0; offset < bytes.length && !broken; offset += blockSize) {
        final end = offset + blockSize < bytes.length ? offset + blockSize : bytes.length;
        process.stdin.write(base64Encode(bytes.sublist(offset, end)));
        await process.stdin.flush();
        onProgress?.call(end);
      }
      await process.stdin.close();
    } on Object {
      broken = true;
    }
    if (broken) process.kill();
    return result;
  }

  /// Adds a `Host` entry for the machine to `~/.ssh/config`: **as the work user, never root**.
  ///
  /// Appended, after a copy of the file is kept; an entry of that name that already says the same
  /// is left alone, and one that says something else is never overwritten.
  ///
  /// With [hostKeys] the machine is trusted with those alone. Such an entry stands first in the file: ssh takes the
  /// first value it finds, so nothing the file says of other hosts loosens it.
  Future<String> addHostEntry({
    required String alias,
    required String host,
    required String user,
    required String keyFile,
    List<String>? hostKeys,
  }) async {
    final entry =
        'Host $alias\n'
        '    HostName $host\n'
        '    User $user\n'
        '    IdentityFile ${keyFile.contains(' ') ? '"$keyFile"' : keyFile}\n'
        '    IdentitiesOnly yes\n'
        '    ForwardAgent no\n'
        '${hostKeys == null ? '' : _pinnedPart(alias, host)}';
    final directory = Directory(sshDirectory);
    if (!directory.existsSync()) {
      directory.createSync(recursive: true);
      await _keepPrivate(directory.path, directory: true);
    }
    final config = File('${directory.path}/config');
    final before = config.existsSync() ? config.readAsStringSync() : '';
    final isThere = before.contains(entry);
    if (!isThere && RegExp('^Host\\s+${RegExp.escape(alias)}\\s*\$', multiLine: true).hasMatch(before)) {
      throw MachineSetupFailed(
        '~/.ssh/config already has a Host $alias that says something else, so nothing was written.',
      );
    }
    if (hostKeys != null) {
      final known = File(_pinFile(alias))..writeAsStringSync([for (final key in hostKeys) '$host $key\n'].join());
      await _keepPrivate(known.path);
    }
    if (isThere) return '~/.ssh/config already has $alias.';
    if (before.isNotEmpty) {
      final kept = '${config.path}.before-$alias';
      File(kept).writeAsStringSync(before);
      await _keepPrivate(kept);
    } else {
      config.createSync();
    }
    await _keepPrivate(config.path);
    if (hostKeys != null) {
      // What stood before the first Host line holds for every host, and still does under one that names them all.
      final first = before
          .split('\n')
          .where((line) => line.trim().isNotEmpty && !line.trim().startsWith('#'))
          .firstOrNull;
      final forAll = first != null && !RegExp(r'^\s*(host|match)[\s=]', caseSensitive: false).hasMatch(first);
      config.writeAsStringSync('$entry${before.isEmpty ? '' : '\n'}${forAll ? 'Host *\n' : ''}$before', flush: true);
      return 'Added Host $alias to ~/.ssh/config.';
    }
    final separator = before.isEmpty || before.endsWith('\n\n') ? '' : (before.endsWith('\n') ? '\n' : '\n\n');
    config.writeAsStringSync('$separator$entry', mode: FileMode.append, flush: true);
    return 'Added Host $alias to ~/.ssh/config.';
  }

  /// The file naming the only host keys [alias] is trusted with.
  String _pinFile(String alias) => '$sshDirectory/$alias.known_hosts';

  /// What an entry says beyond the others where it trusts the keys in [_pinFile] alone. A command chooses for itself
  /// whether it may ask, so that is not said here.
  String _pinnedPart(String alias, String host) => [
    ('Port', '22'),
    ('HostKeyAlias', host),
    for (final MapEntry(:key, :value) in pinnedHostSshPolicy(
      _pinFile(alias).replaceAll(r'\', '/').replaceAll('%', '%%'),
    ).entries)
      if (!const {'BatchMode', 'IdentitiesOnly', 'ForwardAgent'}.contains(key)) (key, value),
  ].map((each) => '    ${each.$1} ${each.$2}\n').join();

  /// Where the machine of the entry written here for [alias] is and the keys it is pinned to; null where it is not
  /// pinned. Where the file of the keys is gone, there are none, and nothing is trusted.
  HostPin? pinWrittenFor(String alias) {
    final entry = entryWrittenFor(alias)?.entry;
    final address = addressWrittenFor(alias);
    if (entry == null || address == null || !entry.endsWith(_pinnedPart(alias, address))) return null;
    final known = File(_pinFile(alias));
    return (
      address: address,
      keys: [
        if (known.existsSync())
          for (final line in known.readAsLinesSync())
            if (line.startsWith('$address ')) line.substring(address.length + 1),
      ],
    );
  }

  /// The `Host` entry this interface wrote for [alias], and the key it names — or null when
  /// `~/.ssh/config` holds none **in exactly the form [addHostEntry] writes**. An entry somebody
  /// wrote by hand, or changed since, is theirs, and is never offered for removal.
  ({String entry, String keyFile})? entryWrittenFor(String alias) {
    final config = File('$sshDirectory/config');
    if (!config.existsSync()) return null;
    final text = config.readAsStringSync();
    final written = RegExp(
      '^Host ${RegExp.escape(alias)}\n    HostName (\\S+)\n    User \\S+\n'
      '    IdentityFile ("[^"\n]+"|\\S+)\n    IdentitiesOnly yes\n(?:    ForwardAgent no\n)?',
      multiLine: true,
    ).firstMatch(text);
    if (written == null) return null;
    final pinned = _pinnedPart(alias, written.group(1)!);
    return (
      entry: '${written.group(0)}${text.startsWith(pinned, written.end) ? pinned : ''}',
      keyFile: written.group(2)!.replaceAll('"', ''),
    );
  }

  /// The address the `Host` entry written here for [alias] leads to, or null where there is none.
  String? addressWrittenFor(String alias) =>
      RegExp(r'^    HostName (\S+)$', multiLine: true).firstMatch(entryWrittenFor(alias)?.entry ?? '')?.group(1);

  /// Whether a `Host` entry other than [alias]'s names [keyFile], so deleting it would break that.
  bool keyUsedElsewhere(String keyFile, String alias) {
    final config = File('$sshDirectory/config');
    if (!config.existsSync()) return false;
    final others = config.readAsStringSync().replaceFirst(entryWrittenFor(alias)?.entry ?? '', '');
    return RegExp('^\\s*IdentityFile\\s+"?${RegExp.escape(keyFile)}"?\\s*\$', multiLine: true).hasMatch(others);
  }

  /// Takes the entry [addHostEntry] wrote for [alias] out of `~/.ssh/config`, and nothing else.
  ///
  /// The file as it was is kept beside it first, owner-only, as when the entry was added.
  Future<String> removeHostEntry(String alias) async {
    final written = entryWrittenFor(alias);
    if (written == null) return '~/.ssh/config has no Host $alias written here, so nothing was changed.';
    final config = File('$sshDirectory/config');
    final before = config.readAsStringSync();
    final kept = '${config.path}.before-forgetting-$alias';
    File(kept).writeAsStringSync(before);
    await _keepPrivate(kept);
    final after = before.replaceFirst(written.entry, '').replaceAll(RegExp('\n{3,}'), '\n\n');
    config.writeAsStringSync(after.trim().isEmpty ? '' : after, flush: true);
    await _keepPrivate(config.path);
    final known = File(_pinFile(alias));
    if (known.existsSync()) known.deleteSync();
    return 'Removed Host $alias from ~/.ssh/config; the file as it was is kept as ${kept.split('/').last}.';
  }

  /// The directory containing the person's SSH configuration.
  String get sshDirectory => '$_home/.ssh';

  /// Runs [command] — the machine's own, as Porelo named it — with [value] on its standard input, and
  /// answers null when it worked or what it said when it did not.
  ///
  /// **The value is on standard input and nowhere else**: never an argument, never a file here. It
  /// is what an ssh key needs, because a key is a file and the machine's prompt reads one line.
  Future<String?> storeOnTheMachine(List<String> command, String value) async {
    final result = await _run(command, input: value);
    if (result.exitCode == 0) return null;
    final said = '${result.stderr}'.trim();
    return said.isEmpty ? 'It ended with exit code ${result.exitCode}.' : said;
  }

  /// Runs [command], a line the machine named, with standard input closed: its exit code and the last line it wrote to
  /// standard error. What it writes to standard output is never parsed, logged or shown, so a value it prints goes
  /// nowhere from here.
  Future<({int code, String said})> runOnTheMachine(List<String> command) async {
    final result = await _run(command, input: '');
    final said = '${result.stderr}'.trim().split('\n').last.trim();
    return (code: result.exitCode, said: said);
  }
}

/// A step of preparing a machine failed, in words that say which.
class MachineSetupFailed implements Exception {
  /// Constructor taking what went wrong.
  const MachineSetupFailed(this.message);

  /// What went wrong, never quoting a private key.
  final String message;

  @override
  String toString() => message;
}
