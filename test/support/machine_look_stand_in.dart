import 'dart:io';

import 'package:porelo_frontend/src/app/host_keys.dart';
import 'package:porelo_frontend/src/app/machine_look.dart';
import 'package:porelo_frontend/src/app/setup_script.dart' show packagedSetupScript;

/// A machine that is looked at: its key, what the setup script answers there, and what the login may do.
class MachineStandIn implements HostKeys {
  /// Constructor taking whether its key is known, what the script prints, and the login's number and `sudo`.
  MachineStandIn({
    this.known = true,
    this.changed = false,
    String? printed,
    this.uid = 1000,
    this.sudo = (0, ''),
    this.listens = false,
  }) : printed = printed ?? answer();

  /// What stands in for the carried script.
  static const script = 'echo marker\n';

  /// An answer of the script; without [porelo] and [accounts] of a machine that has none.
  static String answer({bool supported = true, bool systemd = true, bool porelo = false, String? accounts}) =>
      '{"v":1,"system":{"id":"debian","version":"13","name":"Debian GNU/Linux 13","processor":"x86_64"},'
      '"supported":$supported,"systemd":$systemd,"processors":4,"memory":17179869184,"freeDisk":120000000000'
      '${porelo || accounts != null ? ',"porelo":{"version":"0.6.0"}' : ''}'
      '${accounts == null ? '' : ',"accounts":$accounts'}}';

  final bool known;
  final bool changed;
  final String printed;
  final int uid;
  final (int, String) sudo;

  /// Whether a daemon of the login listens there.
  final bool listens;

  /// What ssh says while it refuses the login.
  String? refused;

  final checked = <String>[];
  final accepted = <String>[];
  final dropped = <String>[];
  final ran = <({List<String> command, String? input})>[];

  /// A look at it as `rowan`.
  MachineLook look({String login = 'rowan', String? destination = 'rowan@203.0.113.10'}) =>
      MachineLook(login: login, destination: destination, keys: this, run: run, script: () async => script);

  Future<ProcessResult> run(List<String> command, {String? input}) async {
    if (command.contains('-G')) return ProcessResult(0, 0, '', '');
    ran.add((command: command, input: input));
    if (refused case final said?) return ProcessResult(0, 255, '', said);
    // Without a Porelo there is no script there that could be asked.
    if (command.last.contains(packagedSetupScript) && !printed.contains('"porelo"')) return ProcessResult(0, 2, '', '');
    return command.last.contains('--inspect')
        ? ProcessResult(0, 0, '$printed\n', '')
        : ProcessResult(0, sudo.$1, '$uid\n${listens ? 'listens\n' : ''}', sudo.$2);
  }

  @override
  Future<HostKeyCheck> check(String destination) async {
    checked.add(destination);
    return HostKeyCheck(
      destination: destination,
      host: destination.split('@').last,
      known: known,
      changed: changed,
      fingerprints: known ? const [] : const ['256 SHA256:abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQ (ED25519)'],
    );
  }

  @override
  Future<void> accept(HostKeyCheck check) async => accepted.add(check.destination);

  @override
  Future<void> drop(HostKeyCheck check) async => dropped.add(check.destination);
}
