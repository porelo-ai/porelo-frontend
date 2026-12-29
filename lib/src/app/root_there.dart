import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:porelo_host/porelo_host.dart' show quoteForAShell;

import '../wire/limit_factors.dart';
import 'machine_setup.dart' show MachineSetupFailed;
import 'machines.dart' show openSsh;

/// How a login becomes root on a machine that is added.
enum ToRoot {
  /// It is root already.
  isRoot,

  /// By `sudo`, which asks nothing.
  sudo,

  /// By `sudo`, which asks for the login's password.
  sudoWithPassword,
}

/// Whether `sudo -n`, which ended with [code] and [said] in English, refused the login for good: no sudo can be run, or
/// the login may not use it. Any other end only means that it does not go without asking, as each sudo says in words of
/// its own.
bool sudoRefusesForGood(int code, String said) =>
    code == 126 ||
    code == 127 ||
    const [
      // sudo
      'not in the sudoers file',
      'may not run sudo',
      'is not allowed to',
      // sudo-rs
      "I'm afraid I can't do that",
    ].any(said.contains);

/// Has a command run on a machine that is reached another way than by its address, as a VM over a connection that checked
/// its own key: it answers what `run` makes of the whole command line.
typedef Through = Future<ProcessResult> Function(
  List<String> command,
  Future<ProcessResult> Function(List<String> whole) run,
);

/// Runs commands on a machine that is added, as the login and as root: over ssh to [destination], or [through] what
/// reaches it, or on this computer where both are null. Where [throughAsRoot] is given, that way is root's.
class RootThere {
  /// Constructor taking how the login becomes root and, where `sudo` asks, what answers the password. [start] starts a
  /// program, in a test another one.
  RootThere({
    required this.toRoot,
    this.destination,
    this.through,
    this.throughAsRoot,
    this.password,
    Future<Process> Function(List<String> command)? start,
  }) : _start = start ?? ((command) => Process.start(command.first, command.sublist(1)));

  /// How the login becomes root.
  final ToRoot toRoot;

  /// What ssh is given, or null.
  final String? destination;

  /// Reaches a machine without an address, or null.
  final Through? through;

  /// Reaches it as root, where that way needs no `sudo`; [toRoot] is then [ToRoot.isRoot].
  final Through? throughAsRoot;

  /// The password `sudo` asks for, as the person typed it. It goes on standard input alone.
  final String Function()? password;

  final Future<Process> Function(List<String> command) _start;

  /// Runs [command] as the login.
  Future<ProcessResult> asTheLogin(String command, {String? input, void Function(String line)? onLine}) =>
      _there(['sh', '-c', command], _encoded(input), onLine);

  /// Runs [command] as root, with [input] or [bytes] on its standard input.
  Future<ProcessResult> asRoot(String command, {String? input, List<int>? bytes, void Function(String line)? onLine}) {
    final given = bytes ?? _encoded(input);
    return switch (toRoot) {
      ToRoot.isRoot => _there(['sh', '-c', command], given, onLine, way: throughAsRoot),
      ToRoot.sudo => _there(['sudo', '-n', 'sh', '-c', command], given, onLine),
      // `-k` asks each time: with a password still remembered, sudo would leave the typed one to the command as input.
      ToRoot.sudoWithPassword => _there(
        ['sudo', '-k', '-S', '-p', '', 'sh', '-c', command],
        [...utf8.encode('${password?.call() ?? ''}\n'), ...?given],
        onLine,
      ),
    };
  }

  /// The number of the login there.
  Future<int> get uid async {
    final ran = await asTheLogin('id -u');
    return int.tryParse('${ran.stdout}'.trim()) ??
        (throw MachineSetupFailed('The number of the account there could not be read (exit ${ran.exitCode}).'));
  }

  static List<int>? _encoded(String? input) => input == null ? null : utf8.encode(input);

  Future<ProcessResult> _there(
    List<String> command,
    List<int>? input,
    void Function(String line)? onLine, {
    Through? way,
  }) => (way ?? through)?.call(command, (whole) => _run(whole, input, onLine)) ?? _run(_reach(command), input, onLine);

  List<String> _reach(List<String> command) => destination == null
      ? command
      : [
          openSsh('ssh'),
          '-T',
          for (final option in [
            'BatchMode=yes',
            'StrictHostKeyChecking=yes',
            'ForwardAgent=no',
            'ForwardX11=no',
            'ConnectTimeout=${machineSeconds(10)}',
            // A line that broke is noticed, so what still runs there is followed anew.
            'ServerAliveInterval=${machineSeconds(10)}',
            'ServerAliveCountMax=3',
          ]) ...['-o', option],
          '--',
          destination!,
          command.map(quoteForAShell).join(' '),
        ];

  Future<ProcessResult> _run(List<String> command, List<int>? input, void Function(String line)? onLine) async {
    final process = await _start(command);
    final out = StringBuffer();
    final read = process.stdout
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .forEach((line) {
          out.writeln(line);
          onLine?.call(line);
        });
    final err = process.stderr.transform(const Utf8Decoder(allowMalformed: true)).join();
    try {
      if (input != null) process.stdin.add(input);
      await process.stdin.close();
    } on SocketException {
      // It ended before it took all of it; its exit code and its words say why.
    }
    await read;
    return ProcessResult(process.pid, await process.exitCode, '$out', await err);
  }
}
