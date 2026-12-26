import 'dart:io';

import 'host_command.dart';
import 'host_card_ssh.dart';
import 'programs.dart';
import 'secrets_file.dart';
import 'limit_factors.dart';
import 'ssh.dart';

/// The ssh command for `org refresh` as root on [hostName], to run with the token written to its standard input: the host
/// takes a token only while something waits for one, so this runs only then.
///
/// It holds public values only, and a caller must keep it so: a token is no argument here.
List<String> organizationRefreshArguments({
  required String hostName,
  required String config,
  Map<String, String>? environment,
  bool? windows,
  String? ssh,
}) => rootHostCommandArguments(
  'org refresh',
  hostName: hostName,
  config: config,
  environment: environment,
  windows: windows,
  ssh: ssh,
);

/// The ssh command that runs porelo-host with [command] as root on [hostName], by the pinned [config] of its card.
List<String> rootHostCommandArguments(
  String command, {
  required String hostName,
  required String config,
  Map<String, String>? environment,
  bool? windows,
  String? ssh,
}) {
  final program = ssh ?? systemOpenSsh('ssh', windows: windows);
  HostCardSsh.checkConfigPath(hostName, config, environment: environment, windows: windows ?? Platform.isWindows);
  SecretsFile.checkPath(program, windows: windows);
  return [
    program,
    '-F',
    config,
    for (final entry in pinnedHostSshPolicy('$config.known_hosts').entries) ...['-o', '${entry.key}=${entry.value}'],
    '-o',
    'ControlMaster=no',
    // Root has its own connection: a new host has made no account for a master yet, and its user would not be root.
    '-o',
    'ControlPath=none',
    '-o',
    'ProxyCommand=none',
    '-o',
    'ConnectTimeout=${hostMachineSeconds(10)}',
    '-T',
    '--',
    'root@$hostName',
    poreloHostCommand(command),
  ];
}
