import 'dart:io';

import 'machines.dart' show Machine;
import 'root_there.dart';
import 'wsl.dart';

/// Runs commands in the WSL [distribution], as its own user and, where they need root, as root by `wsl.exe` itself, so
/// `sudo` is never asked. [start] starts a program, in a test another one.
RootThere rootInWsl(String distribution, {Future<Process> Function(List<String> command)? start}) => RootThere(
  toRoot: ToRoot.isRoot,
  through: (command, run) => run(Wsl.runIn(distribution, command)),
  throughAsRoot: (command, run) => run(Wsl.runIn(distribution, command, asRoot: true)),
  // Without it, what wsl.exe itself says is UTF-16.
  start: start ?? (command) => Process.start(command.first, command.sublist(1), environment: const {'WSL_UTF8': '1'}),
);

/// The machine of the WSL [distribution], as this window watches it under [name].
Machine wslMachine(String name, String distribution) =>
    Machine(name: name, socketPath: '', kind: 'wsl', distribution: distribution);

/// Why nothing is installed in a [distribution] whose own user is root, and what to do.
String rootIsTheUserOf(String distribution) =>
    '$distribution runs programs as root, and no task may. Make an account in it, name that account as default under '
    '[user] in its /etc/wsl.conf, restart $distribution, then check again.';
