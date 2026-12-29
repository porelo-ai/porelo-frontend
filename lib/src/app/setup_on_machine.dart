import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:porelo_host/porelo_host.dart' show quoteForAShell;

import 'machine_setup.dart' show MachineSetupFailed;
import 'setup_options.dart';
import 'shown_text.dart' show oneLineShown;

/// Runs one shell command on a machine, [input] on its standard input and every line of its output handed to [onLine] as
/// it arrives. A program that ended before it took all of [input] is answered with its exit code.
typedef RunThere = Future<ProcessResult> Function(String command, {String? input, void Function(String line)? onLine});

/// How one run of the setup script stands on a machine.
enum SetupThere {
  /// It is not there: never started, or gone with a restart of the machine, or another one took its place.
  none,

  /// It runs.
  runs,

  /// It ended, and its exit code is there.
  ended,
}

/// The connection broke before a start was answered: the setup may run there, or not.
class SetupUnanswered extends MachineSetupFailed {
  /// Constructor.
  const SetupUnanswered()
    : super(
        'The connection to the machine was lost while the setup was started. It may run there without this window.',
      );
}

/// Porelo's setup script on a machine, as a service of its own there: it goes on where the connection is lost, and what
/// it printed is read on from the line that was seen last.
///
/// Only its start is root's. What it prints holds no secret and is followed as the account, so a password is asked once.
class SetupOnMachine {
  /// Constructor taking what runs a command as root there and what runs one as the account, and the [folder] and [unit]
  /// the script runs in.
  SetupOnMachine({
    required this._asRoot,
    required this._asTheAccount,
    this.folder = '/run/porelo-setup-window',
    this.unit = 'porelo-setup-window',
  });

  final RunThere _asRoot;
  final RunThere _asTheAccount;

  /// Where the script and what it printed lie there. In `/run`, where only root makes folders and a restart of the
  /// machine leaves nothing.
  final String folder;

  /// The service it runs as.
  final String unit;

  static const _changed = 97;
  static const _runsAlready = 98;
  static const _endLine = 'porelo-setup-window ended with ';
  static final _runNames = RegExp(r'^[0-9a-f]{32}$');

  /// A name for a run, which tells it from every other one there.
  static String newRun() {
    final random = Random.secure();
    return [for (var i = 0; i < 16; i++) random.nextInt(256).toRadixString(16).padLeft(2, '0')].join();
  }

  static String _checked(String run) =>
      _runNames.hasMatch(run) ? run : throw const MachineSetupFailed('This setup cannot be found again.');

  /// Starts [script] with [options] as [run]. Only root can write where it lies, and it runs only as the bytes sent
  /// here. Throws [SetupUnanswered] where it may run all the same, and only another [MachineSetupFailed] where it does not.
  Future<void> start(String run, String script, SetupOptions options) async {
    final digest = sha256.convert(utf8.encode(script));
    final arguments = options.arguments().map(quoteForAShell).join(' ');
    final inside =
        'cd /; umask 022; sh "\$1/porelo-setup.sh" $arguments > "\$1/out" 2>&1 < /dev/null; '
        'echo \$? > "\$1/code.new"; mv "\$1/code.new" "\$1/code"';
    final ran = await _asRoot(
      'set -eu; umask 022; d=${quoteForAShell(folder)}; '
      'if systemctl is-active --quiet $unit; then exit $_runsAlready; fi; '
      'rm -rf -- "\$d"; mkdir -m 755 -- "\$d"; cat > "\$d/porelo-setup.sh"; '
      'echo "$digest  \$d/porelo-setup.sh" | sha256sum -c --status || exit $_changed; '
      ': > "\$d/out"; echo ${_checked(run)} > "\$d/run"; '
      'systemd-run --quiet --collect --unit=$unit sh -c ${quoteForAShell(inside)} setup "\$d"',
      input: script,
    );
    switch (ran.exitCode) {
      case 0:
        return;
      case _changed:
        throw const MachineSetupFailed('The setup script did not arrive whole, so nothing ran. Start it again.');
      case _runsAlready:
        throw const MachineSetupFailed('A setup started from a window still runs on this machine.');
      // ssh's own code for a connection that broke, and one below 0 for a program here that was ended.
      case final code when code == 255 || code < 0:
        throw const SetupUnanswered();
      default:
        throw MachineSetupFailed(_why('The setup could not be started', ran));
    }
  }

  /// The guard of what follows [run]: another run's lines are never read as its own.
  String _in(String run) => 'd=${quoteForAShell(folder)}; [ "\$(cat "\$d/run" 2>/dev/null)" = ${_checked(run)} ]';

  /// How [run] stands there.
  Future<SetupThere> state(String run) async {
    final ran = await _asTheAccount(
      'if ! { ${_in(run)}; }; then echo none; elif [ -f "\$d/code" ]; then echo ended; '
      'elif systemctl is-active --quiet $unit; then echo runs; elif [ -f "\$d/code" ]; then echo ended; else echo none; fi',
    );
    final said = '${ran.stdout}'.trim();
    return SetupThere.values.where((each) => ran.exitCode == 0 && each.name == said).firstOrNull ??
        (throw MachineSetupFailed(_why('Whether the setup still runs there could not be asked', ran)));
  }

  /// Hands every line [run] printed after the first [seen] to [onLine] until it ends, and answers its exit code. Null
  /// means that it was lost sight of: [state] says whether it goes on, and following it again reads on from there.
  Future<int?> follow(String run, {required void Function(String line) onLine, int seen = 0}) async {
    int? code;
    await _asTheAccount(
      '{ ${_in(run)}; } || exit 1; n=${seen + 1}; '
      'show() { all=\$(wc -l < "\$d/out") || exit 1; '
      'if [ "\$all" -ge "\$n" ]; then sed -n "\${n},\${all}p" "\$d/out"; n=\$((all + 1)); fi; }; '
      'while [ ! -f "\$d/code" ]; do show; systemctl is-active --quiet $unit || [ -f "\$d/code" ] || exit 1; sleep 1; done; '
      // `awk` ends the last line where the script did not, which `wc` does not count.
      'awk "NR >= \$n" "\$d/out"; echo "$_endLine\$(cat "\$d/code")"',
      onLine: (line) {
        if (line.startsWith(_endLine)) {
          code = int.tryParse(line.substring(_endLine.length));
        } else if (code == null) {
          onLine(line);
        }
      },
    );
    return code;
  }

  static String _why(String what, ProcessResult ran) {
    final last = '${ran.stderr}'.trim().split('\n').last.trim();
    return '$what (exit ${ran.exitCode})${last.isEmpty ? '.' : ': $last'}';
  }

  /// What the exit [code] of the setup script, which printed [lines], means for the person. The script ends with 5 for a
  /// package it cannot get as for a check, so its own words say which.
  static String meaning(int code, List<String> lines) => switch (code) {
    0 => 'Porelo is installed.',
    2 => 'The setup script did not understand what it was asked. Nothing was changed.',
    3 => 'The setup script does not know this system. Nothing was changed.',
    4 => 'The setup script did not run as root. Nothing was changed.',
    5 => switch (lines.where((line) => line.startsWith(_ownWords)).lastOrNull) {
      final said? =>
        'The setup stopped: '
            '${oneLineShown(said.substring(_ownWords.length).split('; what is wrong').first.trim(), most: 400)}. '
            'The output says more.',
      null => 'The setup stopped, and the machine is not usable as it stands. The output says why.',
    },
    6 => 'systemd is missing. Nothing was changed.',
    75 => 'Another setup runs on this machine. Nothing was changed; start again once it ended.',
    _ when _installed(lines) => 'The packages could not be installed (exit $code). The output says why.',
    _ => 'The setup script ended with $code. The output says why.',
  };

  static const _ownWords = 'porelo-setup:';

  /// Whether the last command the script printed, since its last heading, installs packages.
  static bool _installed(List<String> lines) =>
      RegExp(r'^ +\$ (apt-get|dnf) (.* )?install ')
          .hasMatch(lines.where((line) => line.startsWith(RegExp(r'== | +\$ '))).lastOrNull ?? '');
}
