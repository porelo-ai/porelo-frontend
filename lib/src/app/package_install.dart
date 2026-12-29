import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'connections.dart';
import 'installation_run.dart';
import 'machines.dart';
import 'porelo_setup.dart';
import 'quiet_after_dispose.dart';

/// Where installing a package on a machine has got to.
enum PackageInstallStep {
  /// The machine is asked what it is and whether this account may install there.
  asking,

  /// The person chooses.
  choosing,

  /// This account cannot install there, or it is not known: [PackageInstall.why] says so, and the line is to be passed on.
  notHere,

  /// It is being installed.
  installing,

  /// It is there, and the machine lists it.
  done,
}

/// One thing to install: its package, and its name as a person calls it.
typedef PackageChoice = ({String package, String name});

/// Installs one of Porelo's packages, an agent or what works with a forge, on a machine that runs Porelo.
///
/// **The machine's own package manager does it, by one line shown before it runs**: in a Lima VM and in WSL with nothing
/// asked, on any other machine in a terminal, where `sudo` may ask for the person's password.
class PackageInstall extends ChangeNotifier with QuietAfterDispose {
  /// For [machine], from what it does not have yet, [offered]; the only one offered is chosen already. [isThere] reads
  /// the machine again and answers whether it has the package, or null where it could not be read; [inATerminal] runs a command where a person types, and answers its exit code, or null where it was put away.
  PackageInstall({
    required this.machine,
    required this.offered,
    required this.isThere,
    required this.inATerminal,
    required this.record,
    StartEntry? start,
  }) : chosen = offered.length == 1 ? offered.single.package : null,
       _start = start ?? _startHere;

  static Future<Process> _startHere(List<String> command) => Process.start(command.first, command.sublist(1));

  /// The machine it is installed on.
  final Machine machine;

  /// What the machine does not have yet, to choose from.
  final List<PackageChoice> offered;

  /// Reads the machine again, and answers whether it has a package now.
  final Future<bool?> Function(String package) isThere;

  /// Runs a command in a terminal.
  final Future<int?> Function(List<String> command, String shown) inATerminal;

  /// Keeps a line that ran, with what it answered.
  final void Function(String line, String said) record;

  final StartEntry _start;

  /// Where it has got to.
  PackageInstallStep step = PackageInstallStep.asking;

  /// The package chosen, or null.
  String? chosen;

  /// Why it cannot be installed from here, in words.
  String? why;

  /// Why the last try did not install it, in words.
  String? problem;

  /// What the running line printed, line by line.
  final List<String> said = <String>[];

  /// The system the machine says it is, or null while it is not known.
  OsRelease? system;

  bool _asRoot = false;

  /// What the machine is asked: who the account is, what groups it is in, and what system it is.
  static const _question = r'echo "porelo-install $(id -u) $(id -Gn)"; cat /etc/os-release';

  /// The groups whose members may run a line as root, on Debian, Ubuntu and Fedora.
  static const _mayInstall = {'sudo', 'wheel', 'admin'};

  /// The line that installs what is chosen, on a machine whose packages come through `apt`, or `dnf`.
  SetupLine line({required bool apt}) {
    final package = chosen ?? '…';
    return SetupLine(
      ['sh', '-c', apt ? 'apt-get update && apt-get install -y $package' : 'dnf install -y $package'],
      asRoot: true,
      why: 'Installs $chosenName.',
    );
  }

  /// The line as a person types it there; both kinds where the system is not known.
  String get shown => switch (system) {
    final known? => line(apt: known.usesApt).shown,
    null => 'On Ubuntu and Debian:\n${line(apt: true).shown}\n\nOn Fedora:\n${line(apt: false).shown}',
  };

  /// What is chosen, as a person calls it.
  String get chosenName => offered.where((each) => each.package == chosen).firstOrNull?.name ?? 'It';

  /// Chooses [package].
  void choose(String? package) {
    chosen = package;
    notifyListeners();
  }

  /// Asks the machine what it is and whether this account may install there.
  Future<void> look() async {
    step = PackageInstallStep.asking;
    why = null;
    notifyListeners();
    final ask = EntryWay.to(machine)?.says(_question);
    if (ask == null) return _cannot('Nothing here reaches a shell on ${machine.name}.');
    final (:code, :lines) = await _run(ask, limit: const Duration(seconds: 30));
    if (isDisposed) return;
    final at = lines.indexWhere((each) => each.startsWith('porelo-install '));
    if (code != 0 || at < 0) {
      final last = lines.where((each) => each.trim().isNotEmpty).lastOrNull;
      return _cannot('${machine.name} could not be asked what it is${last == null ? '' : ': $last'}.');
    }
    final account = lines[at].split(' ');
    final release = OsRelease.parse(lines.sublist(at + 1).join('\n'));
    if (!release.usesApt && release.id != 'fedora') {
      return _cannot('Porelo has packages for Ubuntu, Debian and Fedora, and ${machine.name} runs ${release.name}.');
    }
    system = release;
    _asRoot = account[1] == '0';
    // In a Lima VM and in WSL root is the person's own, whatever the groups say.
    final unasked = EntryWay.to(machine)?.asRootUnasked(const ['true']) != null;
    if (!unasked && !_asRoot && machine.rootLogin.isEmpty && !account.skip(2).any(_mayInstall.contains)) {
      return _cannot(
        [
          'Your account on ${machine.name} may not install packages there.',
          machine.howItsLoginIsNamed,
        ].join(' ').trim(),
      );
    }
    step = PackageInstallStep.choosing;
    notifyListeners();
  }

  void _cannot(String words) {
    why = words;
    step = PackageInstallStep.notHere;
    notifyListeners();
  }

  /// Installs what is chosen, by the line shown, and reads the machine again. It ends by itself where the
  /// dialog is closed meanwhile, since a broken off installation leaves the machine's packages broken.
  Future<void> install() async {
    final package = chosen;
    final release = system;
    if (package == null || release == null || step != PackageInstallStep.choosing) return;
    final runs = line(apt: release.usesApt);
    step = PackageInstallStep.installing;
    problem = null;
    said.clear();
    notifyListeners();
    final unasked = EntryWay.to(machine)?.asRootUnasked(runs.command);
    int? code;
    if (unasked != null) {
      final ran = await _run(
        unasked,
        onLine: (line) {
          said.add(line);
          notifyListeners();
        },
      );
      code = ran.code;
      record(runs.shown, [...ran.lines, 'exit $code'].join('\n'));
    } else {
      final typed = onTheMachine(machine.asRootLogin, [
        if (!_asRoot && !machine.rootLoginIsRoot) 'sudo',
        ...runs.command,
      ], terminal: true);
      code = typed == null ? null : await inATerminal(typed, runs.shown);
      record(runs.shown, code == null ? 'put away before it ended' : 'exit $code');
    }
    final there = await isThere(package);
    if (there ?? false) {
      step = PackageInstallStep.done;
    } else {
      step = PackageInstallStep.choosing;
      problem = code == null
          ? 'The terminal was closed before $chosenName was installed.'
          : code != 0
          ? '$chosenName was not installed: the line ended with $code.'
          : there == null
          ? '$chosenName is installed, and ${machine.name} could not be read again.'
          : '$chosenName is installed, and Porelo on ${machine.name} does not list it.';
    }
    notifyListeners();
  }

  Future<({int code, List<String> lines})> _run(
    List<String> command, {
    void Function(String line)? onLine,
    Duration? limit,
  }) async {
    final lines = <String>[];
    void take(String line) {
      lines.add(line);
      onLine?.call(line);
    }

    try {
      final process = await _start(command);
      // Nothing is typed into it, so a program that asks ends at once instead of waiting.
      unawaited(process.stdin.close().catchError((Object _) {}));
      Future<void> read(Stream<List<int>> from) =>
          from.transform(const Utf8Decoder(allowMalformed: true)).transform(const LineSplitter()).forEach(take);
      final all = Future.wait([read(process.stdout), read(process.stderr)]).then((_) => process.exitCode);
      if (limit == null) return (code: await all, lines: lines);
      final code = await all.timeout(
        limit,
        onTimeout: () {
          process.kill();
          lines.add('no answer within ${limit.inSeconds} seconds');
          return -1;
        },
      );
      return (code: code, lines: lines);
    } on ProcessException catch (failed) {
      take('${command.first} could not be started: ${failed.message}');
      return (code: 127, lines: lines);
    }
  }
}
