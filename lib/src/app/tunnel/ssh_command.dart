import 'dart:io' show ProcessException, ProcessResult;

import 'package:porelo_host/porelo_host.dart' show HostCardSsh;

import '../connections.dart';
import '../loopback_carrier.dart';
import '../machines.dart';
import '../other_account.dart';
import '../person_only_relay.dart';
import '../host_keys.dart' show hostKeyPinRefusal;
import '../../wire/limit_factors.dart';

/// The command that raises [machine]'s connection, with [messengerSocket] returned to it for a card.
///
/// `-N` because nothing is run at the far end; `ExitOnForwardFailure` so a forward that cannot
/// bind fails the process rather than leaving `ssh` up with no socket under it, which would
/// read as connected.
List<String> sshCommand(Machine machine, {String? messengerSocket, int? matrixHere}) => machine.hostCard != null
    ? cardCommand(machine, messengerSocket, matrixHere: matrixHere)
    : machine.host.startsWith('-')
    ? throw ArgumentError('A machine’s ssh address must not start with a dash.')
    : <String>[
        openSsh('ssh'),
        ...machine.loginSshOptions,
        '-N',
        if (machine.kind != 'host') ...<String>['-o', 'BatchMode=yes'],
        '-o', 'ExitOnForwardFailure=yes',
        '-o', 'ServerAliveInterval=${machineSeconds(15, machine: machine.name)}',
        // A connection of its own, whatever the person's ssh config says: through their master the
        // forward would live in the master, and letting go of this process would leave it running.
        if (machine.kind != 'host') ...<String>['-o', 'ControlMaster=no', '-o', 'ControlPath=none'],
        // Whatever the person's config says, ssh never removes what is at the socket path before it binds there.
        '-o', 'StreamLocalBindUnlink=no',
        '-L', '${machine.socketPath}:${machine.remoteSocket}',
        machine.host,
      ];

/// The options that hold a Lima VM to the key kept for it, whichever Lima wrote [config], its `ssh.config`.
///
/// ssh takes the first value it meets, so each stands before that file's own: the port is Lima's, the trust this
/// window's. An older Lima switches the check off, `NoHostAuthenticationForLocalhost` among it; a newer one pins the
/// key in a file of its own. The account a person chose stands before Lima's own, unless it is signed in [asLima].
List<String> limaTrust(Machine machine, String config, {bool asLima = false}) => <String>[
  '-F',
  config,
  for (final option in [
    if (!asLima && machine.account.isNotEmpty) 'User=${machine.account}',
    'StrictHostKeyChecking=yes',
    sshPath('UserKnownHostsFile', machine.limaKnownHosts),
    'GlobalKnownHostsFile=/dev/null',
    'KnownHostsCommand=none',
    'HostKeyAlias=${limaKeyAlias(machine)}',
    'HostKeyAlgorithms=ssh-ed25519',
    'NoHostAuthenticationForLocalhost=no',
    'UpdateHostKeys=no',
    'ForwardAgent=no',
    'BatchMode=yes',
  ]) ...['-o', option],
];

/// The name [Machine.hostKey] stands under in [Machine.limaKnownHosts], free of the port, which changes at each start
/// of the VM. In lower case, as ssh compares it.
String limaKeyAlias(Machine machine) => 'porelo-${machine.host.toLowerCase()}';

/// The command that keeps this window's one connection to a Lima VM, with [config], the `ssh.config` Lima wrote: in
/// the foreground, a process of this window's own that ends with it, and never Lima's own shared connection.
List<String> limaCommand(Machine machine, String config) => <String>[
  openSsh('ssh'),
  ...limaTrust(machine, config),
  '-M',
  '-N',
  for (final option in [
    sshPath('ControlPath', machine.controlSocket!),
    'ControlPersist=no',
    'ConnectTimeout=${machineSeconds(10, machine: machine.name)}',
    'ServerAliveInterval=${machineSeconds(15, machine: machine.name)}',
    'ServerAliveCountMax=2',
    'StreamLocalBindUnlink=no',
  ]) ...['-o', option],
  machine.host,
];

/// The command that runs [program] as root in the Lima VM of [machine], which is signed in to as another account than
/// Lima's: that one may have no `sudo`, Lima's needs no password. A connection of its own, as Lima's account and held to
/// the very host key [machine] is; what runs is told of the person's account as if that one had called `sudo`.
List<String> limaRootCommand(Machine machine, List<String> program) => <String>[
  openSsh('ssh'),
  ...limaTrust(machine, machine.limaConfig, asLima: true),
  for (final option in [
    'ControlMaster=no',
    'ControlPath=none',
    'ConnectTimeout=${machineSeconds(10, machine: machine.name)}',
  ]) ...['-o', option],
  '-T',
  machine.host,
  OtherAccount.asRootFor(machine.account, program).map(quoteForAShell).join(' '),
];

/// Whether [arguments], a running process's, are those of the ssh this window keeps the connection to [machine] with:
/// its configuration, for a Lima VM the [limaConfig] Lima wrote, its sockets here and its destination.
bool isMasterOf(Machine machine, List<String> arguments, {String? limaConfig}) {
  final config = machine.isLima ? limaConfig : machine.sshConfig;
  bool has(String option, String value) {
    for (var i = 0; i + 1 < arguments.length; i++) {
      if (arguments[i] == option && arguments[i + 1] == value) return true;
    }
    return false;
  }

  return arguments.length > 4 &&
      arguments.first.split('/').last == 'ssh' &&
      config != null &&
      has('-F', config) &&
      arguments.contains('-M') &&
      (machine.isLima
          ? has('-o', sshPath('ControlPath', machine.controlSocket!))
          : has('-L', '${machine.socketPath}:${machine.hostCard!.daemonSocket}')) &&
      arguments.last == machine.host;
}

/// Where Porelo's daemon listens in a Lima VM for the account with [uid].
String limaDaemonSocket(int uid) => '/run/user/$uid/porelo/porelod.sock';

/// The command that has the kept connection of [machine], a Lima VM, forward its socket here to [far] in the VM.
List<String> limaForwardCommand(Machine machine, String far) => <String>[
  openSsh('ssh'),
  ...machine.loginSshOptions,
  '-o',
  'StreamLocalBindUnlink=no',
  '-O',
  'forward',
  '-L',
  '${machine.socketPath}:$far',
  machine.host,
];

/// The command that raises a host card's shared master.
List<String> cardCommand(Machine machine, String? messengerSocket, {int? matrixHere}) {
  final card = machine.hostCard!;
  return [
    openSsh('ssh'),
    '-F',
    machine.sshConfig,
    '-M',
    '-N',
    '-o',
    'ExitOnForwardFailure=yes',
    '-o',
    'ServerAliveInterval=${machineSeconds(15, machine: machine.name)}',
    '-o',
    'ServerAliveCountMax=2',
    for (final (port, socket) in card.forwardsAt(matrixHere: matrixHere))
      if (PersonOnlyRelay.here) ...[
        '-L',
        '${card.relaySocket(machine.sshConfig, port)}:$socket',
      ] else
        for (final spec in HostCardSsh.listenSpecs(port, socket)) ...['-L', spec],
    // Whatever the card's config says, ssh never removes what is at the socket path before it binds there.
    '-o',
    'StreamLocalBindUnlink=no',
    '-L',
    '${machine.socketPath}:${card.daemonSocket}',
    if (messengerSocket != null) ...['-R', '${card.returnSocket}:$messengerSocket'],
    card.name,
  ];
}

/// The command that carries one connection of [role] to [machine]'s card host on Windows: an ssh of its own through
/// the card's config, running the host's relay for that role alone. The host maps the role to its fixed socket and
/// refuses any other word, a path, an option or a second argument. [marker] is written as a line of its own right before
/// the relay, so what a login profile prints never reaches the client.
List<String> carryRoleCommand(Machine machine, CarriedRole role, {required String marker}) => [
  openSsh('ssh'),
  '-F',
  machine.sshConfig,
  '-T',
  '--',
  machine.hostCard!.name,
  inTheLoginShell('echo $marker; porelo service connect ${role.word}'),
];

/// Each port of [card] with the role it carries to.
Map<int, CarriedRole> rolesOf(HostCardSsh card, {int? matrixHere}) => {
  ?card.webPort: CarriedRole.forgeWeb,
  ?card.gitPort: CarriedRole.forgeGit,
  if (card.matrixPort != null) (matrixHere ?? card.matrixPort!): CarriedRole.homeserver,
};

/// [said] explained for [host], naming the key ssh would use where it refused every key offered.
Future<String?> explainSshRefusal(
  String said,
  String host,
  Future<ProcessResult> Function(List<String> command) run, {
  List<String> options = const <String>[],
}) async {
  if (options.isNotEmpty && said.contains('Host key verification failed')) return hostKeyPinRefusal;
  final needKey = said.contains('Permission denied') && said.contains('publickey');
  final config = needKey ? await _sshConfigFor(host, run, options: options) : null;
  return whySshRefused(said, host, sshConfig: config);
}

/// What `ssh -G` resolves for [host], or null where it cannot say: an empty answer would read as
/// "no key is named", which is not what a failed `ssh -G` knows.
Future<String?> _sshConfigFor(
  String host,
  Future<ProcessResult> Function(List<String> command) run, {
  List<String> options = const <String>[],
}) async {
  if (host.isEmpty || host.startsWith('-')) return null;
  try {
    final result = await run(<String>[openSsh('ssh'), ...options, '-G', host]);
    return result.exitCode == 0 ? '${result.stdout}' : null;
  } on ProcessException {
    return null;
  }
}

/// What ssh's refusal to log into [host] means for the person, from its own words on stderr; null
/// where they do not tell. Measured on the walk VM: an agent holding nine keys was cut
/// off with "Too many authentication failures" before it offered the right one.
String? whySshRefused(String said, String host, {String? sshConfig}) {
  if (said.contains('Too many authentication failures')) {
    return '$host stopped listening after the first few keys your ssh agent offered, before the one it '
        'accepts. Name that key for $host in ~/.ssh/config (IdentityFile …, and IdentitiesOnly yes), '
        'or hold fewer keys in the agent.';
  }
  if (said.contains('Permission denied') && said.contains('publickey')) {
    final key = sshConfig == null ? null : keySshWouldUse(sshConfig, host);
    return '$host accepted none of the keys your ssh agent offered. The account there needs your public '
        'key in its ~/.ssh/authorized_keys, or the account does not exist yet.'
        '${key == null ? '' : ' $key'}';
  }
  if (said.contains('Host key verification failed')) {
    return 'This computer does not know $host’s SSH host key yet, or it changed. Log in once with ssh $host in a '
        'terminal and compare the key it shows.';
  }
  if (said.contains('Could not resolve hostname')) return '$host is not a name this computer can find.';
  if (said.contains('Connection refused') || said.contains('timed out') || said.contains('No route to host')) {
    return '$host does not answer on ssh’s port.';
  }
  return null;
}

/// The identity files ssh tries for every host, which `ssh -G` lists when nothing names one.
const Set<String> _defaultSshKeys = <String>{
  '~/.ssh/id_rsa',
  '~/.ssh/id_dsa',
  '~/.ssh/id_ecdsa',
  '~/.ssh/id_ecdsa_sk',
  '~/.ssh/id_ed25519',
  '~/.ssh/id_ed25519_sk',
  '~/.ssh/id_xmss',
};

/// The sentence naming the key `ssh -G` resolved in [sshConfig], or saying none is named when only
/// ssh's default identity files are listed.
String keySshWouldUse(String sshConfig, [String? host]) {
  for (final line in sshConfig.split('\n')) {
    final trimmed = line.trim();
    if (!trimmed.startsWith('identityfile ')) continue;
    final file = trimmed.substring('identityfile '.length).trim().replaceFirst(RegExp(r'^.*/\.ssh/'), '~/.ssh/');
    if (file.isNotEmpty && !_defaultSshKeys.contains(file)) {
      return "It would log in with $file; that key's public half must be in the account's authorized_keys.";
    }
  }
  return host == null || host.isEmpty
      ? 'No key is named for the machine in ~/.ssh/config.'
      : 'No key is named for $host in ~/.ssh/config.';
}
