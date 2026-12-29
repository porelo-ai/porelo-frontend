import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:porelo_host/porelo_host.dart' show quoteForAShell;

import 'quiet_after_dispose.dart';

/// The agents offered when Porelo is set up, as their packages are named. **None is chosen in
/// advance**: which agent somebody works with is theirs to say.
const poreloAgents = <({String package, String name})>[
  (package: 'porelo-agent-claude', name: 'Claude Code'),
  (package: 'porelo-agent-pi', name: 'Pi'),
  (package: 'porelo-agent-omp', name: 'Oh My Pi'),
  (package: 'porelo-agent-codex', name: 'Codex'),
  (package: 'porelo-agent-agy', name: 'Antigravity'),
];

/// The system a distribution says it is, from its `/etc/os-release`.
class OsRelease {
  /// Constructor taking each field as `/etc/os-release` names it.
  const OsRelease({required this.id, required this.version, required this.name});

  /// Read from `/etc/os-release`'s text: `ID`, `VERSION_ID` and `PRETTY_NAME`.
  factory OsRelease.parse(String text) {
    final values = <String, String>{};
    for (final line in const LineSplitter().convert(text)) {
      final at = line.indexOf('=');
      if (at <= 0) continue;
      var value = line.substring(at + 1).trim();
      if (value.length >= 2 && (value.startsWith('"') || value.startsWith("'"))) {
        value = value.substring(1, value.length - 1);
      }
      values[line.substring(0, at).trim()] = value;
    }
    return OsRelease(
      id: values['ID'] ?? '',
      version: values['VERSION_ID'] ?? '',
      name: values['PRETTY_NAME'] ?? values['NAME'] ?? 'an unknown system',
    );
  }

  /// `ID`: `ubuntu`, `debian`, `fedora`.
  final String id;

  /// `VERSION_ID`: `26.04`, `13`, `43`.
  final String version;

  /// `PRETTY_NAME`, as a person reads it.
  final String name;

  /// Whether Porelo supports it: Ubuntu 26.04 or later, Debian 13, Fedora 43 or 44.
  bool get supported => switch (id) {
    'ubuntu' => _atLeast(version, 26, 4),
    'debian' => version == '13',
    'fedora' => version == '43' || version == '44',
    _ => false,
  };

  /// Whether its packages come through `apt`; `dnf` else.
  bool get usesApt => id == 'ubuntu' || id == 'debian';

  static bool _atLeast(String version, int major, int minor) {
    final parts = version.split('.');
    final a = int.tryParse(parts.first) ?? 0;
    final b = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
    return a > major || (a == major && b >= minor);
  }
}

/// A line that runs in a system of this computer, shown before it does.
class SetupLine {
  /// Constructor taking what runs, whether as root, and what for.
  const SetupLine(this.command, {required this.asRoot, required this.why});

  /// What runs, as the program and its arguments; shown joined.
  final List<String> command;

  /// Whether it runs as root, after the person said yes to it.
  final bool asRoot;

  /// What it is for, in words.
  final String why;

  /// The line as a person would type it in the distribution: a line for the shell as root is shown
  /// as `sudo sh -c '…'`, since a redirection after a bare `sudo` would be the person's own.
  String get shown {
    final shell = command.length == 3 && command[0] == 'sh' && command[1] == '-c';
    if (!asRoot) return shell ? command[2] : command.map(_quoted).join(' ');
    return shell ? "sudo sh -c '${command[2].replaceAll("'", r"'\''")}'" : 'sudo ${command.map(_quoted).join(' ')}';
  }

  // Shown as it can be typed: a word a shell would take apart stands in quotes.
  static String _quoted(String word) =>
      RegExp(r'^[A-Za-z0-9_@%+=:,./-]+$').hasMatch(word) ? word : quoteForAShell(word);
}

/// What a Linux system of this computer shares while Porelo is added in it, a WSL distribution or a Lima VM.
abstract class PoreloSetup extends ChangeNotifier with QuietAfterDispose {
  /// Records a line that ran as root or as the user, with what it answered: the operations record.
  void Function(String line, String said)? get record;

  /// What the system says it is, once read.
  OsRelease? system;

  /// Whether a check or a line runs now.
  bool busy = false;

  /// What a line answered, line by line, while it runs and after.
  final List<String> said = <String>[];

  /// Why it stopped, or null.
  String? stopped;

  /// Whether Porelo is missing there, or silent, and can be set up.
  bool get offersTheSetup;
}
