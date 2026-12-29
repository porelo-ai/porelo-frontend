import 'dart:io';

import 'package:flutter/foundation.dart';

import '../wire/limit_factors.dart';
import 'found_machine.dart';
import 'host_keys.dart';
import 'machine_setup.dart' show MachineSetupFailed;
import 'machines.dart' show openSsh;
import 'root_there.dart' show sudoRefusesForGood;
import 'setup_script.dart';
import 'shown_text.dart' show oneLineShown;
import 'tunnel/ssh_command.dart' show explainSshRefusal;

/// The shell command that prints `listens` where a program listens on the socket at [path], which the shell expands.
/// The file alone says nothing: one that was killed leaves it behind.
@visibleForTesting
String saysWhetherOneListens(String path) =>
    // 00010000 marks the listening ones in the kernel's list.
    '[ ! -S "$path" ] || ! grep -qs " 00010000 .* $path\$" /proc/net/unix || echo listens';

/// Looks at a machine before anything is installed: whether it shows a key the person knows, what is on it and what the
/// login may do. It changes nothing there, and nothing runs there before its key is known here.
class MachineLook extends ChangeNotifier {
  /// Constructor taking the person's account there and how it is reached: over ssh as [destination], or this computer
  /// itself where that is null.
  MachineLook({required this.login, this.destination, HostKeys? keys, RunWith? run, Future<String> Function()? script})
    : _keys = keys ?? SshHostKeys(),
      _run = run ?? SshHostKeys.runBounded,
      _script = script ?? carriedSetupScript;

  /// The person's account there.
  final String login;

  /// What ssh is given, or null for this computer.
  final String? destination;

  final HostKeys _keys;
  final RunWith _run;
  final Future<String> Function() _script;
  bool _left = false;

  /// Whether it is being looked at now.
  bool get busy => _busy;
  bool _busy = false;

  /// What is known about its host key, once that was asked; null for this computer.
  HostKeyCheck? get key => _key;
  HostKeyCheck? _key;

  /// Whether the person said they compared the key.
  bool get compared => _compared;
  bool _compared = false;

  /// Whether its key still has to be compared.
  bool get asksForTheKey => _key != null && !_key!.known && _key!.problem == null && !_compared;

  /// What is on it.
  FoundMachine? get found => _found;
  FoundMachine? _found;

  /// The number of the login there.
  int? get uid => _uid;
  int? _uid;

  /// Whether the login can install there, or null where that shows only once `sudo` asked for its password.
  bool? get mayInstall => _mayInstall;
  bool? _mayInstall;

  /// What the login may do, in words.
  String get loginWords => uid == 0
      ? 'The login is root'
      : switch (_mayInstall) {
          true => 'The login may use sudo',
          null => 'sudo asks this login for its password',
          false => 'The login is not root and may not use sudo',
        };

  /// Why it could not be looked at, or null.
  String? get problem => _problem;
  String? _problem;

  /// Why the person cannot go on from here, or null.
  String? get whyNot {
    if (_busy) return null;
    if (_problem != null) return _problem;
    if (asksForTheKey) return 'Compare the key first.';
    final found = _found;
    if (found == null) return 'The machine was not looked at yet.';
    return switch (found.standing) {
      FoundStanding.runs => null,
      FoundStanding.notKnown => 'For whom Porelo runs there could not be read, so nothing is installed over it.',
      FoundStanding.unsupported => 'Porelo cannot be set up on ${found.answer.system.name}.',
      FoundStanding.noSystemd => 'systemd does not run there, and Porelo needs it.',
      FoundStanding.installable when _mayInstall == false =>
        'To install Porelo, the login must be root or may use sudo.',
      FoundStanding.installable => null,
    };
  }

  /// Looks at it, from its key on.
  Future<void> look() => _working(() async {
    _key = null;
    _compared = false;
    if (login.isEmpty) throw const MachineSetupFailed('The name of your account on this computer is not known.');
    if (destination case final destination?) {
      final key = await _keys.check(destination);
      _key = key;
      if (key.problem case final problem?) throw MachineSetupFailed(problem);
      if (!key.known) return;
    }
    await _inspect();
  });

  /// Keeps the key the person compared, and goes on looking.
  Future<void> trustTheKey() => _working(() async {
    final key = _key;
    if (key == null || !asksForTheKey) return;
    try {
      await _keys.accept(key);
    } on FileSystemException catch (failed) {
      throw MachineSetupFailed('The key could not be kept on this computer: ${failed.osError?.message}');
    }
    if (_left) return _keys.drop(key);
    _compared = true;
    await _inspect();
  });

  /// Takes the key out again that was kept here, so that one ticked by a slip is not trusted; one known before stays.
  Future<void> dropTheKey() async {
    final key = _key;
    if (key == null || !_compared) return;
    _compared = false;
    _found = null;
    try {
      await _keys.drop(key);
    } on FileSystemException catch (failed) {
      _problem = 'The key could not be taken out again on this computer: ${failed.osError?.message}';
    }
    _said();
  }

  Future<void> _working(Future<void> Function() work) async {
    if (_busy) return;
    _busy = true;
    _problem = null;
    _found = null;
    _uid = null;
    _mayInstall = null;
    _said();
    try {
      await work();
    } on MachineSetupFailed catch (failed) {
      _problem = failed.message;
    } on FormatException catch (failed) {
      _problem = failed.message;
    } on ProcessException catch (failed) {
      _problem = '${failed.executable} could not be run on this computer.';
    } finally {
      _busy = false;
      _said();
    }
  }

  Future<void> _inspect() async {
    // The script of an installed Porelo knows that Porelo; one that does not know the question yet ends with 2. The
    // carried one is sent only where there is none, so a machine Porelo runs on needs nothing of this computer.
    var ran = await _there('[ -f $packagedSetupScript ] || exit 2; exec sh $packagedSetupScript --inspect </dev/null');
    if (ran.exitCode == 2) ran = await _there('exec sh -s -- --inspect', input: await _script());
    if (ran.exitCode != 0) throw MachineSetupFailed(await _whyFailed(ran));
    final may = await _there(
      'id -u; ${saysWhetherOneListens(r'/run/user/$(id -u)/porelo/porelod.sock')}; LC_ALL=C sudo -n true',
    );
    final [number, ...rest] = '${may.stdout}'.trim().split('\n');
    final uid = int.tryParse(number);
    if (uid == null) throw MachineSetupFailed(await _whyFailed(may));
    final found = FoundMachine.read('${ran.stdout}', login: login, answersTheLogin: rest.contains('listens'));
    _uid = uid;
    _mayInstall = uid == 0 || may.exitCode == 0
        ? true
        : sudoRefusesForGood(may.exitCode, '${may.stderr}')
        ? false
        : null;
    _found = found;
  }

  Future<String> _whyFailed(ProcessResult ran) async {
    final said = '${ran.stderr}'.trim();
    if (destination case final destination? when ran.exitCode == 255) {
      final why = await explainSshRefusal(said, destination, _run);
      if (why != null) return why;
    }
    if (ran.exitCode == 124) return 'The machine gave no answer in time.';
    final last = said.split('\n').last.trim();
    return 'The machine could not be looked at (exit ${ran.exitCode})'
        '${last.isEmpty ? '.' : ': ${oneLineShown(last, most: 200)}'}';
  }

  /// Runs [command] there by a plain shell, whatever shell the login has, with [input] on its standard input.
  Future<ProcessResult> _there(String command, {String input = ''}) => _run([
    if (destination case final destination?) ...[
      openSsh('ssh'),
      '-T',
      for (final option in [
        'BatchMode=yes',
        'StrictHostKeyChecking=yes',
        'ForwardAgent=no',
        'ForwardX11=no',
        'ConnectTimeout=${machineSeconds(10)}',
      ]) ...['-o', option],
      '--',
      destination,
      "sh -c '${command.replaceAll("'", r"'\''")}'",
    ] else ...[
      'sh',
      '-c',
      command,
    ],
  ], input: input);

  void _said() {
    if (!_left) notifyListeners();
  }

  @override
  void dispose() {
    _left = true;
    super.dispose();
  }
}
