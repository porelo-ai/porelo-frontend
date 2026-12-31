import 'package:porelo_host/porelo_host.dart'
    show
        HostCardSsh,
        pinnedHostSshOptions,
        poreloHostKnownHosts,
        poreloHostSshConfig,
        systemOpenSsh,
        unixSocketPathLimitOnMac;

import 'connection_trial.dart';
import 'connections.dart';
import 'desk.dart';
import 'drafts.dart' show removeDraftCopies;
import 'mac_sockets.dart' show makeOwnFolder;
import 'run_here.dart' show WorkspaceRefused;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' show sha256;
import 'package:flutter/foundation.dart';
import 'package:porelo_frontend/client.dart';

import 'fleet_backend.dart';
import 'fleet_model.dart';
import 'host_keys.dart';
import 'host_logins.dart';
import 'lima.dart';
import 'other_account.dart';
import '../wire/daemon_connection.dart';
import '../wire/info.dart';
import '../wire/limit_factors.dart';
import 'loopback_carrier.dart';
import 'machine_functions.dart';
import 'machine_setup.dart';
import 'tunnel.dart';
import 'windows_vault_unlock.dart' show hostUnlockerHere;
import 'window_log.dart' show windowLog;
import 'wsl.dart';
import 'settings.dart';

/// Uses Windows' OpenSSH tools so PATH cannot select another installation and agent.
String windowsOpenSsh(String program) => systemOpenSsh(program, windows: true);

/// Selects the same OpenSSH installation for every command on this desktop.
String openSsh(String program, {Desk? on}) {
  final here = on ?? desk;
  return here.isWindows ? windowsOpenSsh(program) : program;
}

/// The one machine of [all] whose card names [host] under [login] and that [isTheMachine] takes for the machine the
/// organization names; null where none is, or several are, since then whose list is whose cannot be told.
Machine? cardMachineOf(
  Iterable<Machine> all,
  String host, {
  required String? login,
  required bool Function(HostCardSsh card) isTheMachine,
}) {
  final matching = [
    for (final each in all)
      if (each.hostCard case final card? when card.name == host && card.login == login && isTheMachine(card)) each,
  ];
  return matching.length == 1 ? matching.single : null;
}

/// What stands where this computer would answer, on one without a Porelo of its own.
const noPoreloHere = 'This computer has no Porelo. Work runs on the machines you add.';

/// One machine this interface can reach.
///
/// A name and a socket path — and, when the interface raises the way in itself, where that
/// machine is. **Both kinds must keep working.** A socket somebody else forwarded is the path
/// with no credential handling in it at all, so a machine described by a path is opened exactly
/// as it always was: nothing raised, nothing supervised, nothing taken down.
@immutable
class Machine {
  /// Constructor taking what to call it and where its socket is.
  ///
  /// [host] and [remoteSocket] are given only for a machine this interface reaches itself. With
  /// no [host] it is a socket somebody else forwarded, and stays untouched.
  const Machine({
    required this.name,
    required this.socketPath,
    this.host = '',
    this.remoteSocket = '',
    this.kind = '',
    this.distribution = '',
    this.identity = '',
    this.hostProject = '',
    this.hostCard,
    this.sshConfig = '',
    this.vm = '',
    this.account = '',
    this.hostKey = '',
    this.rootLogin = '',
    this.unknownFields = const <String, Object?>{},
    this.disconnected = false,
  });

  /// The Lima VM [vm] on this Mac, pinned to [hostKey], reached over one ssh connection of this window's own. Its
  /// address and port are Lima's and read at each connection, so only the VM and its key are kept. The user is Lima's
  /// too, unless a person chose another [account] of the VM.
  factory Machine.lima({
    required String name,
    required String vm,
    required String hostKey,
    String account = '',
    bool disconnected = false,
    Map<String, Object?> unknownFields = const <String, Object?>{},
    Map<String, String>? environment,
  }) => Machine(
    name: name,
    kind: 'lima',
    vm: vm,
    account: account,
    hostKey: hostKey,
    host: vm.isEmpty ? '' : 'lima-$vm',
    socketPath: name.isEmpty ? '' : _limaEndpoint(name, vm, account, '', environment),
    disconnected: disconnected,
    unknownFields: unknownFields,
  );

  // Named by the whole of what tells the VM's entry from another: `build.1` and `build-1` are two machines, and a
  // command over the other one's connection would run in the wrong VM.
  static String _limaEndpoint(String name, String vm, String account, String use, [Map<String, String>? environment]) {
    if (desk.isMac && desk.home.isEmpty) return '';
    final folder = desk.isMac ? socketFolderOnMac : File(endpointFor(name, environment: environment)).parent.path;
    return '$folder/m-${sha256.convert(utf8.encode(jsonEncode([name, vm, use, if (account.isNotEmpty) account]))).toString().substring(0, 16)}';
  }

  /// This machine with a local endpoint of its own for one [use] beside its watching, as a trial.
  Machine withEndpointFor(String use) =>
      withSocketPath(isLima ? _limaEndpoint(name, vm, account, use) : endpointFor('$name $use'));

  /// Uses another local socket endpoint without changing the destination or its trust policy.
  Machine withSocketPath(String path) => Machine(
    name: name,
    socketPath: path,
    host: host,
    remoteSocket: remoteSocket,
    kind: kind,
    distribution: distribution,
    identity: identity,
    hostProject: hostProject,
    hostCard: hostCard,
    sshConfig: sshConfig,
    vm: vm,
    account: account,
    hostKey: hostKey,
    rootLogin: rootLogin,
    unknownFields: unknownFields,
    disconnected: disconnected,
  );

  /// The same entry with [login], a login with its address, as the one that becomes root there.
  Machine withRootLogin(String login) => _reachedAs(host, rootLogin: login);

  /// This machine reached with the login that becomes root there, where one is kept: the account that runs work may have
  /// neither `sudo` nor a password.
  Machine get asRootLogin =>
      rootLogin.isEmpty || !_takesARootLogin ? this : _reachedAs(rootLogin, rootLogin: rootLogin);

  /// Whether the login kept is root itself, which needs no `sudo`.
  bool get rootLoginIsRoot => _takesARootLogin && rootLogin.startsWith('root@');

  /// What helps where something there needs root and this window knows no login that becomes it; empty where it knows one
  /// or needs none.
  String get howItsLoginIsNamed => !_takesARootLogin || rootLogin.isNotEmpty
      ? ''
      : 'This window does not know the login you set $name up with, root or one that may use sudo: name it at '
            'Add a user… on its page, and it is kept.';

  bool get _takesARootLogin => kind.isEmpty && needsATunnel && !rootLogin.startsWith('-');

  Machine _reachedAs(String host, {required String rootLogin}) => Machine(
    name: name,
    socketPath: socketPath,
    host: host,
    remoteSocket: remoteSocket,
    kind: kind,
    distribution: distribution,
    identity: identity,
    hostProject: hostProject,
    hostCard: hostCard,
    sshConfig: sshConfig,
    vm: vm,
    account: account,
    hostKey: hostKey,
    rootLogin: rootLogin,
    unknownFields: unknownFields,
    disconnected: disconnected,
  );

  /// The same entry, marked as a person's decision to stay away from it or not.
  Machine withDisconnected(bool value) => Machine(
    name: name,
    socketPath: socketPath,
    host: host,
    remoteSocket: remoteSocket,
    kind: kind,
    distribution: distribution,
    identity: identity,
    hostProject: hostProject,
    hostCard: hostCard,
    sshConfig: sshConfig,
    vm: vm,
    account: account,
    hostKey: hostKey,
    rootLogin: rootLogin,
    unknownFields: unknownFields,
    disconnected: value,
  );

  /// The machine to open when nothing has been stored yet.
  ///
  /// The local daemon, unless `PORELO_SOCKET` names another socket — a forwarded one, or the mock
  /// while the interface is being worked on. [environment] is injectable so this can be held to
  /// that: it was quietly dropped once during the rework that made several machines possible, and
  /// nothing noticed until the window said it could not connect to a daemon nobody was running.
  ///
  /// On Windows this computer is the person's WSL distribution, reached through `wsl.exe`
  /// ([thisComputersDistribution]); until it is found, an entry of the kind `wsl` naming none, which says so.
  /// On macOS it is the Lima VM found for it ([thisComputersVm]).
  factory Machine.local({Map<String, String>? environment}) {
    if (desk.isWindows) {
      final distribution = thisComputersDistribution ?? '';
      return Machine(
        name: distribution.isEmpty ? 'this computer' : distribution,
        socketPath: '',
        kind: 'wsl',
        distribution: distribution,
        account: thisComputersAccount,
      );
    }
    final socket = (environment ?? Platform.environment)['PORELO_SOCKET'];
    if (socket == null || socket.isEmpty) {
      if (thisComputersVm case final vm? when desk.isMac) return vm;
      return Machine(name: desk.isMac ? 'this computer' : 'this machine', socketPath: Backend.local().socketPath);
    }
    return Machine(name: socket.split('/').last, socketPath: socket);
  }

  /// On Windows, the WSL distribution that is this computer once it was found; null before, and on Linux.
  static String? thisComputersDistribution;

  /// The account of [thisComputersDistribution] a person chose; empty for the one WSL starts with.
  static String thisComputersAccount = '';

  /// On macOS, the listed entry of the Lima VM that is this computer once one was found; null before, and elsewhere.
  static Machine? thisComputersVm;

  /// The mock, when somebody is working on the interface: where `PORELO_SOCKET` points, or where
  /// `tool/mock_daemon.dart` puts its socket by default.
  factory Machine.mock({Map<String, String>? environment}) {
    final socket = (environment ?? Platform.environment)['PORELO_SOCKET'] ?? '';
    if (socket.isEmpty || socket == defaultMockSocket) {
      return const Machine(name: 'mock', socketPath: defaultMockSocket);
    }
    return Machine(name: socket.split('/').last, socketPath: socket);
  }

  /// Where `tool/mock_daemon.dart` puts its socket unless told otherwise.
  static const String defaultMockSocket = '/tmp/porelo-mock.sock';

  /// Reads one back from what was stored.
  ///
  /// **Every field is checked rather than cast.** That file is a person's own JSON, editable by
  /// hand and written by older versions of this program; a number where a path belongs used to
  /// throw during the load, and the load runs where nobody is waiting for it — so the symptom was
  /// an interface that opened with the machine list silently reduced to the local daemon, which
  /// is indistinguishable from having lost the list.
  ///
  /// **An entry of a kind this build does not know is kept, every field of it.** The file is also
  /// read by `porelo-intellij`, and written by later versions of this program: dropping what is not
  /// understood here would lose a machine somebody set up elsewhere, the next time this list is
  /// saved.
  ///
  /// **An entry that names a host but no `socket` gets this window's own endpoint for it** under the runtime folder
  /// of [environment]: the plugin, which writes this file too, leaves the local end to the window.
  factory Machine.fromStored(Map<String, Object?> stored, {Map<String, String>? environment}) {
    final card = stored.containsKey('hostCard') ? HostCardSsh.fromStored(stored['hostCard']) : null;
    // A card's daemon is the login's socket on its host, whatever an older build saved: one with the account's uid or
    // return socket named it by the uid, and an earlier layout put it elsewhere.
    final older = card != null && _text(stored['remoteSocket']) != card.daemonSocket;
    final name = _text(stored['name']);
    if (card == null && stored['kind'] == 'lima') {
      return Machine.lima(
        name: name,
        vm: _text(stored['vm']),
        // One that is there and does not read is never taken for none, which would sign in as another account.
        account: _accountIn(stored),
        hostKey: _text(stored['hostKey']),
        disconnected: stored['disconnected'] == true,
        environment: environment,
        unknownFields: {..._unknownIn(stored)}
          ..removeWhere((field, _) => const {'vm', 'hostKey', 'account'}.contains(field)),
      );
    }
    final kind = card != null && _text(stored['kind']).isEmpty ? 'host' : _text(stored['kind']);
    final inWsl = kind == 'wsl';
    final host = _text(stored['host']);
    // A server prepared with no project names a host and no daemon at all; it keeps none, so it stays that.
    final serverOnly = kind == 'host' && card == null && _text(stored['remoteSocket']).isEmpty;
    final ownEndpoint =
        _text(stored['socket']).isEmpty &&
        host.isNotEmpty &&
        name.isNotEmpty &&
        (kind.isEmpty || kind == 'host') &&
        !serverOnly &&
        // A tunnel serves the endpoint only where it has a remote socket to forward from, or a card does.
        (card != null || _text(stored['remoteSocket']).isNotEmpty) &&
        !desk.isWindows;
    return Machine(
      name: name,
      socketPath: ownEndpoint ? endpointFor(name, environment: environment) : _text(stored['socket']),
      host: host,
      remoteSocket: older ? card.daemonSocket : _text(stored['remoteSocket']),
      // A card host is stored without its kind, so the plugin, which reads this file, takes it as a machine.
      kind: kind,
      distribution: _text(stored['distribution']),
      account: inWsl ? _accountIn(stored) : '',
      identity: _text(stored['identity']),
      hostProject: _text(stored['hostProject']),
      hostCard: card,
      sshConfig: _text(stored['sshConfig']),
      rootLogin: _text(stored['rootLogin']),
      disconnected: stored['disconnected'] == true,
      unknownFields: {..._unknownIn(stored)}..removeWhere((field, _) => inWsl && field == 'account'),
    );
  }

  static String _accountIn(Map<String, Object?> stored) => switch (stored['account']) {
    null => '',
    final String named when named.isNotEmpty => named,
    _ => '?',
  };

  // The VM and its key are a Lima entry's alone, and the account that and a WSL entry's; any other kind keeps what it holds under those names as it stands.
  static Map<String, Object?> _unknownIn(Map<String, Object?> stored) => <String, Object?>{
    for (final entry in stored.entries)
      if (!_knownFields.contains(entry.key)) entry.key: entry.value,
  };

  static const Set<String> _knownFields = <String>{
    'name',
    'socket',
    'host',
    'remoteSocket',
    'kind',
    'distribution',
    'identity',
    'hostProject',
    'hostCard',
    'sshConfig',
    'rootLogin',
    'disconnected', //
  };

  static String _text(Object? value) => value is String ? value : '';

  /// The login that becomes root there with its address, as `root@203.0.113.10`: the one the machine was first reached
  /// with, beside the account that runs work. Empty where it is not known.
  final String rootLogin;

  /// Whether the person disconnected it: it stays listed, nothing connects to it until they say so, also after a
  /// restart. `frontend.json` says so with `disconnected: true`.
  final bool disconnected;

  /// What to call it. Shown wherever an action could be ambiguous about where it lands.
  final String name;

  /// The unix socket to open. For a managed machine, the local end this interface creates.
  final String socketPath;

  /// Where the machine is, as `ssh` would be given it. Empty when somebody else forwards it.
  final String host;

  /// The socket on that machine. Empty when somebody else forwards it.
  final String remoteSocket;

  /// Which way in this is, when it is neither a socket nor a machine behind ssh: `wsl` for a WSL
  /// distribution, reached from Windows through `wsl.exe -d <distribution> -- porelo daemon connect`.
  /// A managed server has kind `host` and uses its verified host-card SSH configuration.
  final String kind;

  /// The WSL distribution, for a machine of the kind `wsl`.
  final String distribution;

  /// The Lima VM, for a machine of the kind `lima`, as `limactl` names it.
  final String vm;

  /// The account of [vm] this window signs in as, or of [distribution] it runs programs as, chosen by a person; empty
  /// for the one Lima signs in with or WSL starts with.
  final String account;

  /// The one ed25519 host key [vm] is accepted with, type and key.
  final String hostKey;

  /// Whether it is a Lima VM on this Mac.
  bool get isLima => kind == 'lima';

  /// Whether its way in is one ssh connection this window keeps and shares, a card's or a Lima VM's, raised as part of
  /// connecting to its daemon.
  bool get keepsOneConnection => hostCard != null || isLima;

  /// Where that connection takes the window's other ssh calls, or null for a machine without one.
  String? get controlSocket => hostCard != null
      ? hostCard!.controlSocket(sshConfig)
      : isLima && socketPath.isNotEmpty
      ? _besideTheSocket('v')
      : null;

  /// The ssh configuration Lima keeps for [vm], where it keeps every VM.
  String get limaConfig => '${desk.environment['LIMA_HOME'] ?? '${desk.home}/.lima'}/$vm/ssh.config';

  /// The file naming [hostKey] alone, which a Lima VM's connection is checked against.
  String get limaKnownHosts => _besideTheSocket('k');

  String _besideTheSocket(String letter) =>
      '${socketPath.substring(0, socketPath.lastIndexOf('/') + 1)}$letter-'
      '${sha256.convert(utf8.encode(socketPath)).toString().substring(0, 16)}';

  /// The legacy private key path retained only to recognize obsolete host entries.
  final String identity;

  /// The project whose kept host setup made this machine, empty for older entries.
  final String hostProject;

  /// The verified public card and admitted account transport values, when imported.
  final HostCardSsh? hostCard;

  /// The public OpenSSH configuration shared with Core and plugins.
  final String sshConfig;

  /// Makes a watched host from Core's verified values without a private identity.
  factory Machine.fromHostCard(
    HostCardSsh card, {
    required String socketPath,
    String? sshConfig,
    String hostProject = '',
  }) => Machine(
    name: card.name,
    kind: 'host',
    host: card.name,
    hostProject: hostProject,
    socketPath: socketPath,
    remoteSocket: card.daemonSocket,
    hostCard: card,
    sshConfig: sshConfig ?? card.configPath(environment: desk.environment, windows: desk.isWindows),
  );

  /// What an entry held beyond the fields this build knows, kept so that saving loses nothing.
  final Map<String, Object?> unknownFields;

  /// Whether this is a server prepared with no project: no account of a project and no daemon, so nothing on it is
  /// there to answer, by design. A project put on it gives it a socket, and it is reached as any other.
  bool get serverOnly =>
      kind == 'host' && hostCard == null && identity.isEmpty && remoteSocket.isEmpty && socketPath.isEmpty;

  /// Why this build cannot reach it, or null when it can.
  String? get whyNotReachableHere => whyNotReachableOn(windows: desk.isWindows);

  /// Why it cannot be reached from Linux, or from Windows when [windows] is true, or null when it can.
  ///
  /// A WSL distribution is reached from Windows only. On Windows, a socket entry names a path on a
  /// Linux computer. A machine over ssh uses a byte relay. An entry of
  /// a kind this version does not know is left exactly as it is. Each is said, never tried as a path.
  String? whyNotReachableOn({required bool windows}) => switch (kind) {
    'host' when hostCard == null && identity.isNotEmpty =>
      'This entry is from an older version: remove it and connect again.',
    'host'
        when hostCard != null &&
            (sshConfig.isEmpty || host != hostCard!.name || remoteSocket != hostCard!.daemonSocket) =>
      'The imported machine needs its matching public SSH configuration and daemon endpoint.',
    'host' when hostCard != null => null,
    '' when socketPath.isEmpty && host.isEmpty =>
      '${name.isEmpty ? 'This entry' : name} names neither a host nor a socket in frontend.json.',
    '' when socketPath.isEmpty && remoteSocket.isEmpty =>
      '${name.isEmpty ? 'This entry' : name} names a host but no remoteSocket in frontend.json.',
    'host' when remoteSocket.isEmpty && socketPath.isEmpty =>
      'This server is prepared with no project account or daemon.',
    'host' when hostProject.isEmpty => 'This machine has no verified SSH configuration.',
    '' || 'host' when needsATunnel && host.startsWith('-') => 'A machine’s ssh address must not start with a dash.',
    '' || 'host' when windows && needsATunnel && !_plainRemoteSocket =>
      "The remote socket must be a plain path: letters, digits, '.', '_', '-' and '/'.",
    '' || 'host' when windows && needsATunnel => null,
    '' || 'host' when windows => 'This entry names a socket on a Linux computer, which Windows cannot open.',
    '' || 'host' => null,
    'lima' when !desk.isMac => 'The Lima VM ${vm.isEmpty ? '' : '$vm '}is reached from the Mac it runs on alone.',
    'lima' when !RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]*$').hasMatch(vm) =>
      '${name.isEmpty ? 'This entry' : name} names no Lima VM in frontend.json.',
    'lima' when !RegExp(r'^ssh-ed25519 [A-Za-z0-9+/]+={0,2}$').hasMatch(hostKey) =>
      '${name.isEmpty ? 'This entry' : name} has no host key in frontend.json, so the VM cannot be told from another '
          'program. Remove it and add it again.',
    'lima' when account.isNotEmpty && !isLinuxAccount(account) =>
      '${name.isEmpty ? 'This entry' : name} names no account of $vm this window can sign in as in frontend.json.',
    'lima' when socketPath.isEmpty => 'This window found no folder of yours for its connection to $vm.',
    'lima' => null,
    'wsl' when windows && distribution.isEmpty => noPoreloHere,
    'wsl' when windows && account.isNotEmpty && !isLinuxAccount(account) =>
      '${name.isEmpty ? 'This entry' : name} names no account of $distribution this window can use in frontend.json.',
    'wsl' when windows => null,
    'wsl' =>
      'The WSL distribution ${distribution.isEmpty ? '' : '$distribution '}is reached from '
          'Windows, through wsl.exe, and this build of the interface cannot do that.',
    _ =>
      'This version of the interface does not know machines of the kind "$kind", so it '
          'leaves this one as it is.',
  };

  /// What runs [command] in the WSL distribution of this machine, as the account this window uses there.
  List<String> inWsl(List<String> command) => Wsl.runIn(distribution, command, account: account);

  /// The process carrying the daemon's bytes on Windows, or null for a socket.
  ({String kind, List<String> command})? get relay => relayOn(windows: desk.isWindows, environment: desk.environment);

  /// Builds the relay without consulting the test machine's platform or environment. Over ssh, [marker] is written as a
  /// line of its own right before the relay, so what a login profile prints is told from the daemon's words.
  ({String kind, List<String> command})? relayOn({
    required bool windows,
    required Map<String, String> environment,
    String? marker,
  }) {
    if (!windows) return null;
    if (kind == 'wsl') {
      return distribution.isEmpty ? null : (kind: 'wsl', command: Wsl.relayTo(distribution, account: account));
    }
    if ((kind.isNotEmpty && kind != 'host') || !needsATunnel) return null;
    if (kind == 'host' && whyNotReachableOn(windows: windows) != null) return null;
    if (host.startsWith('-') || !_plainRemoteSocket) return null;
    return (
      kind: 'ssh',
      command: <String>[
        windowsOpenSsh('ssh'),
        ...loginSshOptionsOn(environment: environment, windows: windows),
        '-T',
        if (kind != 'host') ...<String>['-o', 'BatchMode=yes'],
        '-o',
        'ServerAliveInterval=${machineSeconds(15, machine: name)}',
        if (kind != 'host') ...<String>['-o', 'ControlMaster=no', '-o', 'ControlPath=none'],
        '--',
        host,
        inTheLoginShell("${marker == null ? '' : 'echo $marker; '}porelo daemon connect --socket '$remoteSocket'"),
      ],
    );
  }

  bool get _plainRemoteSocket => RegExp(r'^/[A-Za-z0-9._/-]+$').hasMatch(remoteSocket);

  /// Where it is, in a word or two: the host, the WSL distribution, or the socket.
  String get where => switch (kind) {
    '' || 'host' => needsATunnel ? host : socketPath,
    'wsl' => 'WSL: $distribution',
    'lima' => 'Lima: $vm',
    _ => 'kind "$kind"',
  };

  /// SSH options shared by all access to this account.
  List<String> get loginSshOptions => loginSshOptionsOn(environment: desk.environment, windows: desk.isWindows);

  /// Builds account options using the supplied desktop's config and pinned host key.
  List<String> loginSshOptionsOn({required Map<String, String> environment, required bool windows}) {
    if (hostCard != null) {
      // The card config pins trust and identity. On Linux a command goes only through the card's master; Windows'
      // OpenSSH holds none, so there each command opens a connection of its own.
      return windows ? ['-F', sshConfig] : ['-F', sshConfig, '-o', 'ControlMaster=no', '-o', 'ProxyCommand=false'];
    }
    if (isLima) {
      // Only through the kept connection, which alone knows the VM's port and checked its key; where that is gone,
      // `false` makes ssh fail rather than connect by itself.
      return [
        '-F',
        '/dev/null',
        '-o',
        sshPath('ControlPath', controlSocket ?? 'none'),
        '-o',
        'ControlMaster=no',
        '-o',
        'ProxyCommand=/usr/bin/false',
      ];
    }
    if (kind != 'host') return const [];
    if (identity.isNotEmpty) {
      return pinnedHostSshOptions(poreloHostKnownHosts(environment: environment, windows: windows), identity);
    }
    final config = poreloHostSshConfig(hostProject, environment: environment, windows: windows);
    final knownHosts = '$config.known_hosts'.replaceAll('%', '%%');
    return [...pinnedHostSshOptions(knownHosts, ''), '-F', config];
  }

  /// Whether this interface raises the way in to it.
  ///
  /// The one question a person needs answered about a machine in the list, because it decides
  /// what happens when it stops answering — and what happens when the window closes.
  /// Of a Lima VM the far socket is known only once connected, by the uid of its user.
  bool get needsATunnel => host.isNotEmpty && (remoteSocket.isNotEmpty || isLima);

  /// Whether this is this computer's own daemon, at the place this user's Porelo puts its socket:
  /// one the interface can start here, as it starts one it logs into. **Never a WSL distribution**,
  /// nor a machine with no socket: on Windows there is no local daemon, and its socket reads as `''`.
  bool get isThisComputer =>
      kind.isEmpty && !needsATunnel && socketPath.isNotEmpty && socketPath == Backend.local().socketPath;

  /// Whether it is this computer, on Windows its WSL distribution and on macOS its Lima VM; also where this computer
  /// has no Porelo, and so no socket to name. Never what `PORELO_SOCKET` names, which may be another machine's,
  /// forwarded.
  bool get isHere =>
      isThisComputer ||
      isAlwaysListed && (desk.isWindows || isLima || kind.isEmpty && !needsATunnel && socketPath.isEmpty);

  /// Whether its ports are this computer's own, as a WSL distribution's are on Windows: never a Lima VM's, which are
  /// reached through a forward even where the VM is this computer.
  bool get sharesPortsHere => isHere && !isLima;

  /// Whether it is the entry this computer always has, listed always and never forgotten: [Machine.local], or on
  /// Windows the WSL distribution that is this computer, and on macOS the Lima VM, whatever name it was added under.
  bool get isAlwaysListed {
    final local = Machine.local();
    if (local.isLima) return isLima && vm == local.vm;
    return desk.isWindows
        ? kind == 'wsl' && distribution == local.distribution
        : name == local.name && socketPath == local.socketPath;
  }

  /// Whether this interface can start the daemon itself: over its own login, or here.
  bool get canBeStartedHere => whyNotReachableHere == null && (needsATunnel || isThisComputer);

  /// How it is stored between runs.
  ///
  /// Only legacy hosts retain a private identity path; one-click hosts use their written configuration.
  ///
  /// A WSL entry carries no `socket`: the plugin, which reads this file too, drops an entry
  /// without one, rather than opening a Linux path on Windows. Nor does a Lima VM's: only this window's own connection
  /// makes that socket.
  Map<String, Object?> get stored => <String, Object?>{
    'name': name,
    if (!isLima && (kind.isEmpty || socketPath.isNotEmpty)) 'socket': socketPath,
    if (!isLima && host.isNotEmpty) 'host': host,
    if (remoteSocket.isNotEmpty) 'remoteSocket': remoteSocket,
    if (kind.isNotEmpty && hostCard == null) 'kind': kind,
    if (distribution.isNotEmpty) 'distribution': distribution,
    if (identity.isNotEmpty && hostCard == null) 'identity': identity,
    if (hostCard != null) 'hostCard': hostCard!.stored,
    if (sshConfig.isNotEmpty) 'sshConfig': sshConfig,
    if (hostProject.isNotEmpty) 'hostProject': hostProject,
    if (vm.isNotEmpty) 'vm': vm,
    if (account.isNotEmpty) 'account': account,
    if (hostKey.isNotEmpty) 'hostKey': hostKey,
    if (rootLogin.isNotEmpty) 'rootLogin': rootLogin,
    if (disconnected) 'disconnected': true,
    ...unknownFields,
  };

  /// Where Porelo serves the daemon of the account with [uid], on its machine.
  static String porelodSocketFor(int uid) => '/run/user/$uid/porelo/porelod.sock';

  /// What [name] becomes in a path. Two names that differ only in what this replaces share a forward.
  static String slug(String name) => name.replaceAll(RegExp('[^A-Za-z0-9_-]'), '-');

  /// Whether [one] and [other] make one file name and so are one name; a Mac's disk does not tell capitals apart.
  static bool isOneName(String one, String other) => slug(one).toLowerCase() == slug(other).toLowerCase();

  /// Where the local end of a managed forward goes.
  ///
  /// Under the runtime directory, which is the one place already owner-only — the criterion that
  /// the endpoint is readable by nobody else is answered by where it is put, not by what is done
  /// to it afterwards. macOS has no such directory: there it is [socketFolderOnMac], and a name too long for a
  /// socket's path is cut short by its hash. Empty where the person's home is unknown.
  static String endpointFor(String name, {Map<String, String>? environment}) {
    // Windows has no Unix socket to keep: its tunnel makes an endpoint for each run.
    if (desk.isWindows) return '';
    if (desk.isMac) {
      if (desk.home.isEmpty) return '';
      final path = '$socketFolderOnMac/porelo-tunnel-${slug(name)}.sock';
      if (utf8.encode(path).length <= unixSocketPathLimitOnMac) return path;
      return '$socketFolderOnMac/t-${sha256.convert(utf8.encode(slug(name))).toString().substring(0, 16)}';
    }
    final env = environment ?? Platform.environment;
    final runtime =
        env['XDG_RUNTIME_DIR'] ?? '/run/user/${Process.runSync('id', const <String>['-u']).stdout.toString().trim()}';
    return '$runtime/porelo-tunnel-${slug(name)}.sock';
  }

  /// Where this window's sockets lie on macOS, a folder of the person's alone under their cache folder.
  static String get socketFolderOnMac => '${desk.cache}/ssh';

  /// Makes [socketFolderOnMac] where [socketPath] lies in it; no other folder is ever made for a socket.
  static void makeSocketFolderOnMac(String socketPath) {
    if (File(socketPath).parent.path == socketFolderOnMac) makeOwnFolder(socketFolderOnMac);
  }

  /// Whether the socket is readable by anybody but its owner.
  ///
  /// `ssh` creates a forwarded endpoint owner-only, so this should never be true — but it is the
  /// one property of the transport that can be checked from here, and a forward somebody made by
  /// hand can be looser than the socket it forwards.
  bool get readableByOthers {
    try {
      final mode = FileStat.statSync(socketPath).mode;
      return mode & 0x3F != 0; // any group or other bit
    } on FileSystemException {
      return false;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is Machine &&
      other.name == name &&
      other.socketPath == socketPath &&
      other.host == host &&
      other.remoteSocket == remoteSocket &&
      other.kind == kind &&
      other.distribution == distribution &&
      other.identity == identity &&
      other.hostProject == hostProject &&
      other.disconnected == disconnected &&
      other.hostCard == hostCard &&
      other.sshConfig == sshConfig &&
      other.vm == vm &&
      other.account == account &&
      other.hostKey == hostKey &&
      other.rootLogin == rootLogin &&
      mapEquals(other.unknownFields, unknownFields);

  @override
  int get hashCode => Object.hash(
    name,
    socketPath,
    host,
    remoteSocket,
    kind,
    distribution,
    identity,
    hostProject,
    hostCard,
    sshConfig,
    vm,
    account,
    hostKey,
    rootLogin,
  );
}

/// [option] naming the file at [path] on ssh's command line, which would end the path at a blank and expand a `%`.
String sshPath(String option, String path) => '$option="${path.replaceAll('%', '%%')}"';

/// This computer's own Porelo: its own socket, never one `PORELO_SOCKET` forwards from a host; on Windows the WSL
/// distribution and on macOS the Lima VM that is this computer.
Machine thisComputersMachine() => desk.isWindows
    ? Machine.local()
    : (desk.isMac ? Machine.thisComputersVm : null) ??
          Machine(name: 'this machine', socketPath: Backend.local().socketPath);

/// Another host key a Lima VM answers with, as a person looks at it before taking it.
class AnotherKey {
  /// Keeps the entry it was read for and the key.
  const AnotherKey(this.machine, this.key);

  /// The entry as it was listed when the key was read, the key kept until now in it.
  final Machine machine;

  /// The key the VM answers with now.
  final String key;
}

/// Every machine this interface is watching, and which one it is acting on.
///
/// **Connected to all of them, acting on one.** A clearance prompt has a deadline and does not
/// come again, so a machine nobody is connected to is a machine whose blocked work expires
/// unseen. Which one an action lands on is a separate question, and it is answered by [current]
/// — never by which one happens to be reachable.
class Machines extends ChangeNotifier {
  /// Constructor taking where the list is kept and how to reach a machine.
  ///
  /// One machine exists from the moment this does, before anything is read back from disk. The
  /// frame is drawn before [load] can finish, and a frame with no machine behind it has nothing
  /// to draw — which it did, as a crash on the first frame.
  ///
  /// `lookFor` is a machine shown besides the stored ones **only while something answers at its
  /// socket**, and never stored: the mock, so a person working on the interface does not have to
  /// add it to every list they keep. `answers` says whether something does.
  Machines(
    this._settings, {
    FleetBackend Function(Machine)? reach,
    Tunnels? tunnels,
    this._lookFor,
    Future<bool> Function(String socket)? answers,
    HostKeys? hostKeys,
    MachineSetup? setup,
    bool Function()? poreloIsInstalledHere,
    this._now = DateTime.now,
    this._retryAfter = const Duration(seconds: 2),
    this._relaysBySsh = _relaysBySshHere,
    Future<String?> Function()? thisComputersDistribution,
    Lima? lima,
    Wsl? wsl,
  }) : _named = thisComputersDistribution,
       lima = lima ?? Lima(),
       wsl = wsl ?? Wsl(),
       _reach = reach ?? overSocket,
       _poreloHere = poreloIsInstalledHere ?? _hasAPorelo,
       hostKeys = hostKeys ?? SshHostKeys(),
       setup = setup ?? MachineSetup(),
       _answers = answers ?? _answersAt,
       tunnels =
           tunnels ??
           Tunnels(
             settings: _settings,
             carrierBudget: CarrierBudget.window,
             lima: lima,
             unlocker: hostUnlockerHere(poreloHere: poreloIsInstalledHere ?? _hasAPorelo),
           ) {
    // On Windows the distribution is found again by [load], for this list, whatever an earlier one found.
    if (desk.isWindows) {
      Machine.thisComputersDistribution = null;
      Machine.thisComputersAccount = '';
    }
    Machine.thisComputersVm = null;
    final local = Machine.local();
    _machines.add(local);
    _selected = local.name;
    // On Windows it names no distribution yet; [load] asks for one and opens this entry only where there is none.
    // Nor is anything opened on macOS before the Lima VM that is this computer was looked for.
    if (!desk.isWindows && !_vmIsThisComputer) _open(local);
  }

  final Settings _settings;

  /// The Lima VMs of this Mac.
  final Lima lima;

  /// The WSL distributions of this Windows user.
  final Wsl wsl;

  /// Whether this is the listed VM or distribution that stands for this computer's Porelo.
  bool controlsVm(Machine machine) =>
      _machines.contains(machine) &&
      machine.isAlwaysListed &&
      (desk.isMac && machine.isLima && machine.vm.isNotEmpty ||
          desk.isWindows && machine.kind == 'wsl' && machine.distribution.isNotEmpty);

  final Map<String, ({bool running, String? memory})> _vmStates = {};
  final Set<String> _vmChanges = {};

  /// Whether this window is carrying out a requested start or stop, also after its dialog closed.
  bool changingVm(Machine machine) => _vmChanges.contains(machine.name);

  final Set<String> _takingOff = {};

  /// Whether Porelo is being taken off [machine] from this window.
  bool takingOff(Machine machine) => _takingOff.contains(machine.name);

  /// Whether this window itself keeps away from [machine] for now, so its silence is no fault.
  bool leftAlone(Machine machine) => changingVm(machine) || takingOff(machine);

  /// Asks [rows] nothing while [work] takes Porelo off them, and connects again to those still listed after it. The way
  /// there stays: [work] itself may go over it.
  Future<void> whileTakenOff(List<Machine> rows, Future<void> Function() work) async {
    final names = {for (final each in rows) each.name};
    _takingOff.addAll(names);
    _notify();
    try {
      await _change(() async {
        for (final each in _machines.where((each) => names.contains(each.name)).toList()) {
          _watching.remove(each.name)?.dispose();
          _raiseHolds.remove(each.name);
        }
        _notify();
      });
      await work();
    } finally {
      _takingOff.removeAll(names);
      await _change(() async {
        if (_disposed) return;
        for (final each in _machines.where((each) => names.contains(each.name)).toList()) {
          if (!_watching.containsKey(each.name)) _open(each);
        }
        _notify();
      });
    }
  }

  /// Whether a listed VM or distribution was read as stopped, without calling into it to find out.
  bool stoppedVm(Machine machine) =>
      (machine.isLima || machine.kind == 'wsl') &&
      (_vmStates[machine.name]?.running == false || watching(machine)?.notNow?.stopped == true);

  /// This computer's VM or distribution where it is stopped and is the only machine work could run on, or null.
  Machine? get onlyStoppedVm {
    final candidates = all.where((each) => !each.serverOnly && !lacksPorelo(each)).toList();
    return candidates.length == 1 && controlsVm(candidates.single) && stoppedVm(candidates.single)
        ? candidates.single
        : null;
  }

  /// The last running state read from Lima or WSL; null when it has not been read or that read failed.
  bool? vmRuns(Machine machine) => _vmStates[machine.name]?.running;

  /// Reads only this computer's listed VM on the host, with its memory as Lima lists it.
  Future<({bool running, String? memory})> readVm(Machine machine) async {
    if (!controlsVm(machine)) throw const NotNow('This is not this computer\'s listed Porelo VM or distribution.');
    try {
      final ({bool running, String? memory}) state;
      if (machine.isLima) {
        final vm = (await lima.list()).where((each) => each.name == machine.vm).firstOrNull;
        if (vm == null) throw NotNow('Lima does not list ${machine.vm}. Check it with limactl list and try again.');
        if (!const {'Running', 'Stopped'}.contains(vm.status)) {
          throw NotNow('Lima lists ${machine.vm} as ${vm.status}. Check it with limactl before trying again.');
        }
        final memory = vm.config['memory'];
        final amount = memory is String ? RegExp(r'^([0-9]+(?:\.[0-9]+)?)\s*([KMGT]?i?B)$').firstMatch(memory) : null;
        state = (
          running: vm.running,
          memory: amount != null && double.parse(amount[1]!) > 0 ? '${amount[1]} ${amount[2]}' : null,
        );
      } else {
        final distribution = await wsl.checkedDistribution(machine.distribution);
        if (distribution.version != 2) {
          throw const NotNow('Porelo needs WSL 2. Check the distribution with wsl --list -v.');
        }
        state = (running: distribution.running, memory: null);
      }
      if (!_disposed) {
        _vmStates[machine.name] = state;
        _notify();
      }
      return state;
    } on Object catch (error) {
      _vmStates.remove(machine.name);
      _notify();
      if (error is NotNow) rethrow;
      if (error is WorkspaceRefused) throw NotNow(error.words);
      throw NotNow('The host could not read the VM or distribution: $error. Check it in a terminal and try again.');
    }
  }

  /// Detaches this window before a requested VM change, then reads and connects afresh without starting the guest.
  /// The lock lasts through [change], even when the person closes its progress dialog.
  Future<void> changeVm(Machine machine, Future<void> Function() change) async {
    if (!controlsVm(machine)) throw const NotNow('This VM or distribution is not this computer\'s listed Porelo.');
    if (!_vmChanges.add(machine.name)) throw const NotNow('A start or stop is still running. Wait for it to finish.');
    _notify();
    var detached = false;
    try {
      await _change(() async {
        if (!controlsVm(machine)) throw const NotNow('This machine is no longer on the list. Open My machines again.');
        _watching.remove(machine.name)?.dispose();
        detached = true;
        _notify();
        await tunnels.dropAndUnpublish(machine);
      });
      await change();
    } finally {
      try {
        FleetModel? reopened;
        await _change(() async {
          if (detached && !_disposed && _machines.contains(machine)) {
            _open(machine);
            reopened = watching(machine);
          }
        });
        await reopened?.untilAsked().timeout(machineWait(const Duration(seconds: 45)));
      } finally {
        _vmChanges.remove(machine.name);
        _notify();
      }
    }
  }

  /// Which WSL distribution is this computer, on Windows.
  final Future<String?> Function()? _named;

  Future<String?> _findThisComputer() async {
    if (_named case final named?) return named();
    final look = await wsl.lookForPorelo();
    _elsewhere = look.elsewhere;
    return look.setUp;
  }

  /// The persisted interface choices shared with host preparation.
  Settings get settings => _settings;
  final bool Function() _poreloHere;

  /// Whether this computer has a Porelo of its own to run, the one question for every system. **Most people's has
  /// none**: the work runs on a machine they reach, and a computer without Porelo is not a machine that went silent.
  /// One that answered, or is known to be stopped, is there, wherever it is installed.
  bool get poreloIsInstalledHere =>
      _poreloHere() ||
      _machines.any((machine) {
        final fleet = machine.isHere ? watching(machine) : null;
        // The entry of a Mac itself stands only while no VM was found: its words are about the look for one.
        return fleet != null &&
            (fleet.answered || fleet.notNow != null && !(_vmIsThisComputer && _isTheMacItself(machine)));
      });

  /// Whether [machine] is this computer and has no Porelo of its own: nothing will ever answer there, so it is never
  /// called silent, counted or offered for work.
  bool lacksPorelo(Machine machine) =>
      // Which distribution is this computer is known only once the list was read.
      machine.isHere &&
      !((desk.isWindows || desk.isMac) && !_read) &&
      !poreloIsInstalledHere &&
      !(_lookProblem != null && _isTheMacItself(machine));

  /// Why the last look for the Lima VM that is this computer came to no answer, or null where it came to one: a failed
  /// look is never shown as a Mac without a Porelo.
  String? _lookProblem;

  /// Looks again for the distribution or the Lima VM that is this computer, where none was found: a Porelo may have
  /// been installed in one since.
  Future<void> lookForThisComputer() => _change(() async {
    if (desk.isMac && _read) return _findThisComputersVm();
    if (!desk.isWindows || !_read || Machine.thisComputersDistribution != null) return;
    final before = _elsewhere;
    final found = await _theDistribution();
    if (_disposed) return;
    if (found == null) {
      if (!listEquals(before, _elsewhere)) _notify();
      return;
    }
    _listThisComputer(found);
    _notify();
  });

  /// Whether this list was read once, and the distribution or the Lima VM that is this computer looked for.
  bool _read = false;

  /// Whether `porelod` is on this computer's path, or where an account's own install puts it; on Windows, whether a WSL
  /// distribution with a Porelo in it was found, and on macOS, which has no daemon of its own, a Lima VM.
  static bool _hasAPorelo() {
    if (desk.isWindows) return (Machine.thisComputersDistribution ?? '').isNotEmpty;
    if (desk.isMac) return Machine.thisComputersVm != null;
    final environment = Platform.environment;
    final home = environment['HOME'] ?? '';
    final places = <String>[
      ...(environment['PATH'] ?? '').split(':').where((each) => each.isNotEmpty),
      if (home.isNotEmpty) '$home/.local/bin',
    ];
    return places.any((each) => File('$each/porelod').existsSync());
  }

  final FleetBackend Function(Machine) _reach;

  /// Confirms a machine's host key before the first login.
  final HostKeys hostKeys;

  /// Makes the key a new machine is reached with, and logs in to it as root.
  final MachineSetup setup;
  final Machine? _lookFor;
  final Future<bool> Function(String socket) _answers;

  /// Names shown but never stored.
  final Set<String> _passing = <String>{};

  /// The forwards this interface raised. **Only the ones it raised** — a socket somebody else
  /// forwarded is opened as it always was, and is not in here to be taken down.
  final Tunnels tunnels;
  final Map<String, FleetModel> _watching = <String, FleetModel>{};

  /// Which node each machine turned out to be, by machine name. **Only ever non-empty ids.**
  final Map<String, String> _nodes = <String, String>{};
  final List<Machine> _machines = <Machine>[];
  String? _selected;
  bool _disposed = false;
  Future<void> _changing = Future.value();

  Future<void> _change(Future<void> Function() work) {
    final next = _changing.then((_) => work());
    _changing = next.then<void>((_) {}, onError: (Object error, StackTrace stack) {});
    return next;
  }

  /// Whether something accepts a connection at [socket] within a second.
  ///
  /// On Windows never asked: its socket driver brings the whole computer down when a program ends with such a
  /// connection still open at the other end.
  static Future<bool> _answersAt(String socket) async {
    if (desk.isWindows) return false;
    try {
      final connection = await Socket.connect(
        InternetAddress(socket, type: InternetAddressType.unix),
        0,
      ).timeout(serviceWait(const Duration(seconds: 1)));
      connection.destroy();
      return true;
    } on Object {
      return false;
    }
  }

  /// How [machine] is spoken to over its socket: a start asks for a certificate unless it is this computer.
  static FleetBackend overSocket(Machine machine) =>
      PoreloBackend(backendFor(machine), asksToCertify: !machine.isThisComputer, machine: machine.name);

  /// Where [machine]'s daemon is: its socket, or the relay into its WSL distribution, which is
  /// asked before each connection whether the distribution runs.
  static Backend backendFor(Machine machine) =>
      backendOn(machine, windows: desk.isWindows, environment: desk.environment, budget: CarrierBudget.window);

  /// [backendFor] without consulting the test machine's platform or environment: on Windows, the daemon's ssh relays
  /// of each machine wait for places of [budget]'s, which counts them under its cap of all, and for
  /// their logins, and a call takes one of those that wait ready.
  static Backend backendOn(
    Machine machine, {
    required bool windows,
    required Map<String, String> environment,
    required CarrierBudget budget,
    StartRelay startRelay = Process.start,
    Wsl? wsl,
  }) {
    final relay = machine.relayOn(windows: windows, environment: environment);
    final inWsl = machine.kind == 'wsl' && windows;
    return Backend(
      socketPath: machine.socketPath,
      label: machine.name,
      notReachable: machine.whyNotReachableOn(windows: windows),
      relay: relay?.command,
      whyNotNow: inWsl ? () => (wsl ?? Wsl()).notNow(machine.distribution) : null,
      whyEnded: inWsl ? () => (wsl ?? Wsl()).whyNoPorelo(machine.distribution, account: machine.account) : null,
      admission: relay?.kind == 'ssh' ? budget.daemonOf(machine.name) : null,
      startRelay: startRelay,
      openRelay: relay?.kind == 'ssh'
          ? DaemonLogins(
              HostLogins(machine.name, machine.host, budget, card: machine.hostCard, start: startRelay),
              (marker) => machine.relayOn(windows: windows, environment: environment, marker: marker)!.command,
            ).open
          : null,
    );
  }

  /// Where Porelo's socket is for the account `host` logs in as, asked of the machine, or null when
  /// it could not be asked.
  Future<String?> socketAt(String host) async {
    final uid = await tunnels.loginUidAt(host);
    return uid == null ? null : Machine.porelodSocketFor(uid);
  }

  /// Whether [machine]'s daemon answers within [within], asked over [open] or its own way in. **The
  /// connection is closed whatever came of it**: one that is not answered is a relay and a socket
  /// left open at every look.
  static Future<bool> daemonAnswers(
    Machine machine, {
    Duration within = const Duration(seconds: 10),
    Future<DaemonConnection> Function()? open,
  }) async {
    try {
      await askInfo(
        await (open ?? backendFor(machine).open)(),
        within: serviceWait(within, machine: machine.name),
        machine: machine.name,
      );
      return true;
    } on Object {
      return false;
    }
  }

  /// Tries [machine] as watching it would, without watching it or leaving anything running.
  Future<Trial> tryMachine(Machine machine) => tryAMachine(machine, reach: _reach, tunnels: tunnels);

  /// How many ways into [machine]'s vault there are, or null when it could not be asked.
  Future<int?> keyslotsOn(Machine machine) => countKeyslots(machine, reach: _reach, tunnels: tunnels);

  /// Starts a daemon on [machine], for somebody who has been asked and said yes.
  Future<Started> startPoreloOn(Machine machine) => tunnels.startPoreloOn(machine);

  /// Stops the daemon on [machine], for somebody who has been told what it costs and said yes.
  Future<Started> stopPoreloOn(Machine machine) => tunnels.stopPoreloOn(machine);

  /// Every machine, in the order they were added.
  List<Machine> get all => List<Machine>.unmodifiable(_machines);

  /// Why a machine added now is watched for this run only and not kept, or null where it is kept: the saved list is of
  /// a version this window does not know, and the window leaves it unchanged.
  String? get notKeptBecause => switch (_settings.machinesOfUnknownVersion) {
    null => null,
    final version =>
      'The saved machine list is of version $version, which this version of Porelo does not know, so it is not '
          'changed. Update Porelo, or edit frontend.json.',
  };

  /// The names of the saved machines that cannot be read and so are on no list: no new machine takes one of them.
  List<String> get namesSetAside => [
    for (final name in _settings.machinesSetAside)
      if (name.isNotEmpty) name,
  ];

  bool _isSetAside(String name) => namesSetAside.any((each) => Machine.isOneName(each, name));

  /// What is said of stored machines that are not watched and stay saved as they were: those that did not
  /// read, or the whole list when it is of a version this window does not know.
  String? get setAside {
    final said = [
      if (_settings.machinesOfUnknownVersion case final version?)
        'The saved machine list is of version $version, which this version of Porelo does not know, so it is not read '
            "and not changed; the machines shown are this computer's own. Update Porelo, or edit frontend.json.",
      if (_settings.machinesSetAside.map((name) => name.isEmpty ? '(unnamed)' : name) case final names
          when names.isNotEmpty)
        'The saved machine card of ${names.join(', ')} does not read in this version, so it is not watched. '
            'It stays saved as it was.',
    ];
    return said.isEmpty ? null : said.join(' ');
  }

  /// What is being acted on. There is always one.
  Machine get current => _machines.firstWhere((machine) => machine.name == _selected, orElse: () => _machines.first);

  /// The fleet of the machine being acted on, for a caller that opened it; see [of].
  FleetModel get fleet => of(current);

  /// The fleet of one machine, whether or not it is the one being acted on: for a caller holding a machine it opened.
  ///
  /// A machine listed and not watched yet - while the stored list is adopted, a host's card is replaced or a machine
  /// reconnects - has no fleet, and this throws: whoever reads the machines asks [watching], which says so.
  FleetModel of(Machine machine) =>
      _watching[machine.name] ?? (throw StateError('${machine.name} is not watched: ask whether it is first'));

  /// The fleet of [machine] while it is watched, else null. **For whoever walks [all]**: every stored machine is
  /// listed before the first is opened, and a card's opening speaks before the machines after it are opened.
  FleetModel? watching(Machine machine) => _watching[machine.name];

  /// Hands [look] the fleet watching [machine] now - null while it is listed and not watched yet - at once and on every
  /// change of the machines, a change of any fleet among them, until the returned stop is called. A reconnect hands it
  /// the fleet that watches the machine afterwards, never the one it replaced.
  VoidCallback follow(Machine machine, void Function(FleetModel? fleet) look) {
    var stopped = false;
    void changed() {
      if (!stopped) look(watching(machine));
    }

    addListener(changed);
    changed();
    return () {
      stopped = true;
      removeListener(changed);
    };
  }

  bool _automaticRetriesPaused = false;
  int _retryHolds = 0;

  /// Keeps automatic retries running for a window that is attached; the returned release gives the hold up, once
  /// however often it is called. Retries stop only when every hold given has been released, and run again at the next
  /// hold, so a window closed while another is attached leaves that one's retries running.
  VoidCallback holdAutomaticRetries() {
    _retryHolds++;
    if (_retryHolds == 1) _setRetriesPaused(false);
    var released = false;
    return () {
      if (released) return;
      released = true;
      if (--_retryHolds == 0) _setRetriesPaused(true);
    };
  }

  void _setRetriesPaused(bool paused) {
    _automaticRetriesPaused = paused;
    for (final fleet in _watching.values) {
      if (paused) {
        fleet.pauseAutomaticRetry();
      } else {
        fleet.resumeAutomaticRetry();
      }
    }
  }

  /// Which node [machine] turned out to be, or empty when it has not said.
  String nodeOf(Machine machine) => _nodes[machine.name] ?? '';

  /// The other machines in the list that are the same node as [machine].
  ///
  /// **Empty is never equal to empty.** A daemon older than the method says nothing, and treating
  /// that as a value would report every such machine as the same node — which is the same failure
  /// this exists to prevent, arriving from the other direction.
  List<Machine> sameNodeAs(Machine machine) {
    final id = nodeOf(machine);
    if (id.isEmpty) return const <Machine>[];
    return <Machine>[
      for (final other in _machines)
        if (other != machine && _nodes[other.name] == id) other,
    ];
  }

  /// How many machines are not answering.
  int get unreachable => _watching.values
      .where(
        (fleet) =>
            fleet.reachability == Reachability.unreachable &&
            fleet.notNow?.stopped != true &&
            (fleet.hostReachability == null || fleet.hostReachability == HostReachability.notReached),
      )
      .length;

  /// Reads the machines an earlier run stored and opens all of them.
  ///
  /// Nothing stored leaves the one this started with, which is the local daemon or whatever
  /// `PORELO_SOCKET` names. The machine to look for is added after either, when it answers.
  Future<void> load() => _change(_load);

  Future<void> _load() async {
    final found = desk.isWindows ? await _theDistribution() : null;
    final stored = await _settings.machines();
    final moved = desk.isWindows ? null : _thisMachineMoved(stored);
    if (moved != null) stored[moved] = Machine.local();
    // The VM kept as this computer is known before anything is looked for, so that another one never takes its place.
    _keepThisComputersVm(stored);
    if (stored.isNotEmpty) await _adopt(stored);
    if (desk.isWindows && !_disposed) _listThisComputer(found);
    if (_vmIsThisComputer && !_disposed) await _findThisComputersVm();
    for (final each in _machines.where((each) => _vmIsThisComputer && _isTheMacItself(each)).toList()) {
      if (!_disposed && watching(each) == null) _open(each);
    }
    _read = true;
    if (moved != null && !_disposed) await _remember();
    // An older card is saved again without what it no longer holds, so the plugin reads today's endpoint too.
    if (_settings.olderMachines) await _remember();
    final extra = _lookFor;
    if (extra != null &&
        !_machines.any((each) => each.socketPath == extra.socketPath || each.name == extra.name) &&
        await _answers(extra.socketPath) &&
        !_disposed) {
      _machines.add(extra);
      _passing.add(extra.name);
      _open(extra);
    }
    // Where no machine of this computer's own is listed, nothing will give its factors, and nothing waits for them.
    if (!_machines.any((each) => each.isAlwaysListed) && !_localLimits.isCompleted) _localLimits.complete();
    _notify();
  }

  /// Where in [stored] this machine was saved at a socket that is no longer its own, as under a runtime folder that
  /// changed; null where none was. Only the entry the window itself names *this machine*: a plain socket, no kind, no
  /// host, no tunnel, and only while `PORELO_SOCKET` names no other daemon. Left as saved, the local daemon was listed
  /// again beside it under the same name, which names alone tell apart.
  int? _thisMachineMoved(List<Machine> stored) {
    if ((Platform.environment['PORELO_SOCKET'] ?? '').isNotEmpty) return null;
    final local = Machine.local();
    // Without a local daemon's socket, as on Windows, nothing here is this machine's to have moved.
    if (local.socketPath.isEmpty) return null;
    final at = stored.indexWhere(
      (each) =>
          each.name == local.name &&
          each.kind.isEmpty &&
          each.host.isEmpty &&
          !each.needsATunnel &&
          each.socketPath.isNotEmpty &&
          each.socketPath != local.socketPath,
    );
    return at < 0 ? null : at;
  }

  /// The WSL distribution `wsl.exe` names as this computer, or null where it names none or cannot be asked.
  Future<String?> _theDistribution() async {
    try {
      final found = await _findThisComputer();
      return found == null || found.isEmpty ? null : found;
    } on Object {
      return null;
    }
  }

  /// On Windows this computer is listed whatever was stored, as on Linux the local daemon is from the start: the
  /// distribution of the first stored entry where a person chose its account, else the one [found], else one stored,
  /// else the entry naming none, and each opened once.
  void _listThisComputer(String? found) {
    final stored = _machines.where((each) => each.kind == 'wsl' && each.distribution.isNotEmpty);
    // Where an account was chosen, this computer stands first, so one chosen for another distribution changes nothing.
    final first = stored.firstOrNull;
    Machine.thisComputersDistribution = first != null && first.account.isNotEmpty
        ? first.distribution
        : found ?? first?.distribution;
    Machine.thisComputersAccount =
        stored.where((each) => each.distribution == Machine.thisComputersDistribution).firstOrNull?.account ?? '';
    _dropTheStandIn();
    final listed = _machines.where((each) => each.isAlwaysListed).firstOrNull;
    if (listed != null) {
      if (watching(listed) == null) _open(listed);
      return;
    }
    var local = Machine.local();
    // A machine of another kind, or a saved one that cannot be read, may carry the distribution's name; names tell
    // machines apart.
    if (_machines.any((each) => each.name == local.name) || local.distribution.isNotEmpty && _isSetAside(local.name)) {
      local = Machine(
        name: _nameFor(local.name, kind: 'WSL'),
        socketPath: '',
        kind: 'wsl',
        distribution: local.distribution,
      );
    }
    _machines.insert(0, local);
    _open(local);
    if (!_machines.any((each) => each.name == _selected)) _selected = local.name;
  }

  /// Whether a Lima VM stands for this computer: on macOS, unless `PORELO_SOCKET` names a daemon.
  static bool get _vmIsThisComputer => desk.isMac && (Platform.environment['PORELO_SOCKET'] ?? '').isEmpty;

  /// Takes the first Lima VM of [stored] as this computer: the one found, or added, first. It stays so while it is
  /// stopped, gone or not to be asked. The entry of a Mac without a Porelo goes for it.
  void _keepThisComputersVm(List<Machine> stored) {
    if (!_vmIsThisComputer) return;
    final kept = stored.where((each) => each.isLima && each.vm.isNotEmpty).firstOrNull;
    if (kept == null) return;
    stored.removeWhere(_isTheMacItself);
    Machine.thisComputersVm = kept;
  }

  static bool _isTheMacItself(Machine machine) =>
      machine.kind.isEmpty && machine.host.isEmpty && machine.socketPath == Backend.local().socketPath;

  /// Looks for the Lima VM that is this computer where none is kept, takes its host key, and keeps both. One that
  /// cannot be asked, or whose key cannot be proven, leaves this Mac without one until the next look.
  Future<void> _findThisComputersVm() async {
    if (!_vmIsThisComputer || Machine.thisComputersVm != null) return;
    final LimaVm vm;
    final String key;
    try {
      final look = lima.limactl == null ? null : await lima.lookForPorelo();
      final found = look?.setUp;
      if (found == null) {
        final before = _elsewhere;
        final failedBefore = _lookProblem != null;
        _lookProblem = null;
        _elsewhere = look?.elsewhere ?? const [];
        if (failedBefore || !listEquals(before, _elsewhere)) _notify();
        return;
      }
      vm = found;
      key = await lima.hostKey(found);
    } on Object catch (error) {
      _lookProblem = switch (error) {
        WorkspaceRefused(:final words) => words,
        NotNow(:final message) => message,
        _ => 'Lima listed its VMs in a form this window does not read.',
      };
      windowLog.warn(
        'No Lima VM was taken as this computer: $error',
        sent: 'No Lima VM was taken as this computer.',
        error: error,
      );
      _notify();
      return;
    }
    _lookProblem = null;
    if (_disposed || Machine.thisComputersVm != null) return;
    await _listThisComputersVm(Machine.lima(name: _nameFor(vm.name), vm: vm.name, hostKey: key));
  }

  /// What the VM [vm] is listed as. Another machine may carry the VM's name, and the next one too, also a saved one that
  /// cannot be read; names tell machines apart.
  String _nameFor(String vm, {String kind = 'Lima'}) {
    final taken = {
      for (final each in _machines)
        if (!_isTheMacItself(each)) each.name,
    };
    var name = vm;
    for (var next = 1; taken.contains(name) || _isSetAside(name); next++) {
      name = next == 1 ? '$kind $vm' : '$kind $vm $next';
    }
    return name;
  }

  Future<void> _listThisComputersVm(Machine machine) async {
    _beThisComputer(machine);
    _machines.insert(0, machine);
    _open(machine);
    await _remember();
    _notify();
  }

  // Back to a Mac without a Porelo, for a VM that was listed and could not be saved.
  Future<void> _unlistThisComputersVm(Machine machine) async {
    _watching.remove(machine.name)?.dispose();
    await tunnels.dropFor(machine);
    _machines.remove(machine);
    Machine.thisComputersVm = null;
    final local = Machine.local();
    if (!_machines.any(_isTheMacItself)) _machines.insert(0, local);
    if (_selected == machine.name) _selected = local.name;
    await _rememberAgain();
    if (_disposed) return;
    _open(local);
    _notify();
  }

  /// Has the Lima VM of [machine] be this computer, in place of the entry of a Mac without a Porelo.
  void _beThisComputer(Machine machine) {
    Machine.thisComputersVm = machine;
    for (final standIn in _machines.where(_isTheMacItself).toList()) {
      _machines.remove(standIn);
      _watching.remove(standIn.name)?.dispose();
      if (_selected == standIn.name) _selected = machine.name;
    }
  }

  /// Reads the key the Lima VM of [machine] answers with now, for a person to compare with the one kept.
  Future<AnotherKey> lookAtItsKey(Machine machine) async {
    final vm = await lima.running(machine.vm);
    return AnotherKey(machine, await lima.hostKey(vm));
  }

  /// Takes [seen], the very key a person looked at, for the entry it was read for: every connection to it ends, the
  /// entry is saved, and only then it is connected to anew. Refused where that entry was changed or removed since, or
  /// its VM answers with yet another key by now.
  Future<void> takeItsKey(AnotherKey seen) => _change(() async {
    final old = seen.machine;
    bool listed() => !_disposed && _machines.contains(old);
    const changed = WorkspaceRefused('The machine was changed meanwhile, so its key was left as it is.');
    if (!listed()) throw changed;
    if ((await lookAtItsKey(old)).key != seen.key) {
      throw const WorkspaceRefused('The VM answers with yet another key now, so none was taken. Look at it again.');
    }
    if (!listed()) throw changed;
    final next = Machine.lima(
      name: old.name,
      vm: old.vm,
      account: old.account,
      hostKey: seen.key,
      disconnected: old.disconnected,
      unknownFields: old.unknownFields,
    );
    await _replaceVm(old, next);
  });

  /// Has [next] stand in the place of [old], both entries of one Lima VM or WSL distribution: every connection to it ends, the list is
  /// saved, and only then it is connected to anew. Throws, with [old] back, where it could not be saved, also where
  /// that was only seen by reading it back, for one that must be [held].
  Future<void> _replaceVm(Machine old, Machine next, {bool held = false}) async {
    _raiseHolds.remove(old.name);
    _nodes.remove(old.name);
    _watching.remove(old.name)?.dispose();
    await tunnels.dropFor(old);
    final at = _machines.indexOf(old);
    void put(Machine machine) {
      _machines[at] = machine;
      if (machine.isLima && Machine.thisComputersVm?.vm == machine.vm) Machine.thisComputersVm = machine;
      if (machine.kind == 'wsl' && Machine.thisComputersDistribution == machine.distribution) {
        Machine.thisComputersAccount = machine.account;
      }
    }

    put(next);
    try {
      await _remember();
      if (held && !await _settings.holdsMachine(next)) throw const WorkspaceRefused(_notSaved);
    } on Object {
      // Not saved, so not taken: the old entry would be back at the next start.
      put(old);
      await _rememberAgain();
      if (_disposed) rethrow;
      _open(old);
      _notify();
      rethrow;
    }
    if (_disposed) return;
    if (_selected == old.name) _selected = next.name;
    _open(next);
    _notify();
  }

  // What could not be saved is not saved by the next change either, as that of a preference.
  Future<void> _rememberAgain() async {
    try {
      await _remember();
    } on Object {
      // The store fails still; the list it is given at its next write is this one.
    }
  }

  static const _notSaved = 'The list of machines could not be saved.';

  /// The Lima VMs, on Windows the WSL distributions, with a Porelo that is not set up in the account Lima signs in with
  /// or WSL starts with, that account beside each, as the last look for this computer's found them. Empty where one is
  /// this computer.
  List<PoreloElsewhere> get porelosElsewhere => List.unmodifiable(_elsewhere);
  List<PoreloElsewhere> _elsewhere = const [];

  /// The accounts of [vm] a person may choose from. For [instead] they are read over a connection held to its key.
  Future<List<String>> otherAccountsOf(String vm, {Machine? instead}) async => desk.isWindows
      ? await wsl.otherAccounts(vm)
      : instead == null
      ? await lima.otherAccounts(vm)
      : await OtherAccount(
          tunnels,
          vm: await lima.running(vm),
          hostKey: instead.hostKey,
          account: instead.account,
        ).others();

  /// Has [vm] be this computer, signed in to as its [account], for a person who chose that account and said yes; or, for
  /// [instead], has that entry sign in as it from now on.
  ///
  /// Only now is that account looked at, and no other. The key Lima signs in with is added to the keys it accepts, and
  /// the machine is kept once the sign-in worked. Otherwise the key is taken out again. Throws a [WorkspaceRefused]
  /// that says why, and whether anything stays changed.
  Future<Machine> useAccount({required String vm, required String account, Machine? instead}) async {
    if (desk.isWindows) return _useAccountInWsl(vm, account, instead);
    late Machine kept;
    await _change(() async {
      void refuseWhereChanged() {
        final still = instead == null
            ? Machine.thisComputersVm == null && !_machines.any((each) => each.isLima && each.vm == vm)
            : instead.isLima && instead.vm == vm && _machines.contains(instead);
        if (_disposed || !still) {
          throw const WorkspaceRefused('The list of machines changed meanwhile, so no account was taken.');
        }
      }

      refuseWhereChanged();
      final found = await lima.running(vm);
      final hostKey = instead?.hostKey ?? await lima.hostKey(found);
      kept = await OtherAccount(tunnels, vm: found, hostKey: hostKey, account: account).use(
        trying: tryMachine,
        keep: () async {
          refuseWhereChanged();
          final next = Machine.lima(
            name: instead?.name ?? _nameFor(vm),
            vm: vm,
            account: account,
            hostKey: hostKey,
            unknownFields: instead?.unknownFields ?? const {},
          );
          if (instead != null) {
            await _replaceVm(instead, next, held: true);
          } else {
            await _listThisComputersVm(next);
            if (!await _settings.holdsMachine(next)) {
              await _unlistThisComputersVm(next);
              throw const WorkspaceRefused(_notSaved);
            }
          }
          return next;
        },
      );
    });
    return kept;
  }

  // As [useAccount], for the WSL distribution [name]: `wsl.exe` runs programs as any account, so no key is needed and
  // nothing is written into the account.
  Future<Machine> _useAccountInWsl(String name, String account, Machine? instead) async {
    late Machine kept;
    await _change(() async {
      void refuseWhereChanged() {
        final still = instead == null
            ? Machine.thisComputersDistribution == null &&
                  !_machines.any((each) => each.kind == 'wsl' && each.distribution == name)
            : instead.kind == 'wsl' && instead.distribution == name && _machines.contains(instead);
        if (_disposed || !still) {
          throw const WorkspaceRefused('The list of machines changed meanwhile, so no account was taken.');
        }
      }

      refuseWhereChanged();
      final next = await _inAccount(
        Machine(
          name: instead?.name ?? _nameFor(name, kind: 'WSL'),
          socketPath: '',
          kind: 'wsl',
          distribution: name,
          account: account,
          unknownFields: instead?.unknownFields ?? const {},
        ),
      );
      refuseWhereChanged();
      if (instead != null) {
        _putThisComputersDistributionFirst();
        await _replaceVm(instead, next, held: true);
      } else {
        await _listThisComputersDistribution(next);
      }
      kept = next;
    });
    return kept;
  }

  /// Adds the WSL [distribution] as the machine [name] in the [account] a person chose and said yes to, also beside
  /// another one that is this computer. Only now is that account looked at, and no other. Throws a [WorkspaceRefused] that
  /// says why it was not added, also where it could not be saved.
  Future<Machine> addInAccount({required String name, required String distribution, required String account}) async {
    late Machine added;
    await _change(() async {
      void refuseWhereListed() {
        final listed = _machines.any(
          (each) => each.kind == 'wsl' && each.distribution.isEmpty
              ? false
              : each.name == name || each.kind == 'wsl' && each.distribution == distribution,
        );
        if (_disposed || listed) {
          throw const WorkspaceRefused('The list of machines changed meanwhile, so no account was taken.');
        }
      }

      refuseWhereListed();
      added = await _inAccount(
        Machine(name: name, socketPath: '', kind: 'wsl', distribution: distribution, account: account),
      );
      refuseWhereListed();
      // With none found, it is this computer, in place of the entry naming none.
      if (Machine.thisComputersDistribution == null) return _listThisComputersDistribution(added);
      _machines.add(added);
      try {
        await _remember();
        if (!await _settings.holdsMachine(added)) throw const WorkspaceRefused(_notSaved);
      } on Object {
        _machines.remove(added);
        await _rememberAgain();
        rethrow;
      }
      if (_disposed) return;
      _open(added);
      _notify();
    });
    return added;
  }

  // [machine], once Porelo was found set up in its account of its distribution.
  Future<Machine> _inAccount(Machine machine) async {
    final Machine(:distribution, :account) = machine;
    if (!(await wsl.otherAccounts(distribution)).contains(account)) {
      throw WorkspaceRefused(
        '$account is no account of $distribution that this window may sign in as. Nothing was changed.',
      );
    }
    switch (await wsl.poreloIn(distribution, account: account)) {
      case PoreloInVm.setUp:
        break;
      case PoreloInVm.none || PoreloInVm.installed:
        throw WorkspaceRefused('Porelo is not set up in the account $account of $distribution. Nothing was changed.');
      case null:
        throw WorkspaceRefused('$account of $distribution did not answer. Nothing was changed.');
    }
    final trial = await tryMachine(machine);
    // Set up there, so it is the right account also while its daemon does not run.
    if (!trial.reached && !trial.nothingServing) throw WorkspaceRefused('${trial.words} Nothing was changed.');
    return machine;
  }

  // WSL's default may have changed since the list was made; from the next start on the order tells which one is this
  // computer.
  void _putThisComputersDistributionFirst() {
    final first = _machines.indexWhere((each) => each.kind == 'wsl');
    final here = _machines.indexWhere(
      (each) => each.kind == 'wsl' && each.distribution == Machine.thisComputersDistribution,
    );
    if (here > first) _machines.insert(first, _machines.removeAt(here));
  }

  /// Has the WSL distribution of [machine] be this computer, in place of the entry naming none. Throws, with that one
  /// back, where it could not be saved.
  Future<void> _listThisComputersDistribution(Machine machine) async {
    Machine.thisComputersDistribution = machine.distribution;
    Machine.thisComputersAccount = machine.account;
    _machines.insert(0, machine);
    _dropTheStandIn();
    try {
      await _remember();
      if (!await _settings.holdsMachine(machine)) throw const WorkspaceRefused(_notSaved);
    } on Object {
      _machines.remove(machine);
      Machine.thisComputersDistribution = null;
      Machine.thisComputersAccount = '';
      final local = Machine.local();
      _machines.insert(0, local);
      if (_selected == machine.name) _selected = local.name;
      await _rememberAgain();
      if (!_disposed) _open(local);
      _notify();
      rethrow;
    }
    if (_disposed) return;
    _open(machine);
    _notify();
  }

  /// Takes out the entry naming no distribution, once one is known, and what watched it.
  void _dropTheStandIn() {
    if (Machine.thisComputersDistribution == null) return;
    final standIns = _machines.where((each) => each.kind == 'wsl' && each.distribution.isEmpty).toList();
    for (final standIn in standIns) {
      _machines.remove(standIn);
      _watching.remove(standIn.name)?.dispose();
      if (_selected == standIn.name && _machines.isNotEmpty) _selected = _machines.first.name;
    }
  }

  /// Replaces the set of machines being watched, closing what watched the old ones.
  Future<void> _adopt(List<Machine> machines) async {
    tunnels.checkCards(machines);
    for (final fleet in _watching.values) {
      fleet.dispose();
    }
    _watching.clear();
    for (final machine in _machines) {
      await tunnels.dropFor(machine);
    }
    try {
      await tunnels.replaceCards(machines);
    } on Object {
      for (final machine in _machines) {
        _open(machine);
      }
      _notify();
      rethrow;
    }
    _nodes.clear();
    _machines
      ..clear()
      ..addAll(machines);
    _selected = _machines.first.name;
    for (final machine in _machines) {
      _open(machine);
    }
  }

  /// Adds a machine or replaces a same-name host. The selection stays where it is.
  Future<void> add(Machine machine) => _change(() => _add(machine));

  Future<void> _add(Machine machine) async {
    _raiseHolds.remove(machine.name);
    // A new Porelo in Lima's own account, set up for an entry of another account that let nobody in any more.
    final ofAnother = _machines.where((each) => each.isLima && machine.isLima && each.vm == machine.vm).firstOrNull;
    if (ofAnother != null && ofAnother.account.isNotEmpty && machine.account.isEmpty) {
      return _replaceVm(ofAnother, machine, held: true);
    }
    final ofAnotherInWsl = _machines
        .where((each) => each.kind == 'wsl' && machine.kind == 'wsl' && each.distribution == machine.distribution)
        .firstOrNull;
    if (ofAnotherInWsl != null && ofAnotherInWsl.account.isNotEmpty && machine.account.isEmpty) {
      return _replaceVm(ofAnotherInWsl, machine, held: true);
    }
    final at = _machines.indexWhere((each) => each.name == machine.name && !_givesWayTo(each, machine));
    if (at >= 0) {
      final old = _machines[at];
      if (old.kind != 'host' || machine.kind != 'host') return;
      tunnels.checkCards([..._machines]..[at] = machine);
      _watching.remove(old.name)?.dispose();
      await tunnels.dropFor(old);
      try {
        await tunnels.replaceCards(_machines.map((each) => each == old ? machine : each));
      } on Object {
        _open(old);
        _notify();
        rethrow;
      }
      _nodes.remove(old.name);
      _machines[at] = machine;
      _open(machine);
      await _remember();
      _notify();
      return;
    }
    if (desk.isWindows && machine.kind == 'wsl') {
      // A distribution is one machine, whatever name it was added under.
      if (_machines.any((each) => each.kind == 'wsl' && each.distribution == machine.distribution)) return;
      // With none found, the first one added is this computer, in place of the entry naming none.
      if (Machine.thisComputersDistribution == null) {
        Machine.thisComputersDistribution = machine.distribution;
        Machine.thisComputersAccount = machine.account;
        final selectedTheStandIn = _machines.any(
          (each) => each.name == _selected && each.kind == 'wsl' && each.distribution.isEmpty,
        );
        _dropTheStandIn();
        if (selectedTheStandIn || _machines.isEmpty) _selected = machine.name;
      }
    }
    if (machine.isLima) {
      // A VM is one machine, whatever name it was added under.
      if (_machines.any((each) => each.isLima && each.vm == machine.vm)) return;
      // With none found, the first one added is this computer.
      if (_vmIsThisComputer && Machine.thisComputersVm == null) _beThisComputer(machine);
    }
    await tunnels.registerCards([machine]);
    _machines.add(machine);
    _open(machine);
    await _remember();
    _notify();
  }

  /// Whether [each] is the entry of a computer without Porelo, whose place [machine] takes as the first distribution or
  /// VM added: its name is free for that one.
  static bool _givesWayTo(Machine each, Machine machine) =>
      desk.isWindows &&
          Machine.thisComputersDistribution == null &&
          machine.kind == 'wsl' &&
          machine.distribution.isNotEmpty &&
          each.kind == 'wsl' &&
          each.distribution.isEmpty ||
      _vmIsThisComputer && Machine.thisComputersVm == null && machine.isLima && _isTheMacItself(each);

  /// Saves the watched machines again, after a save that failed once a machine was added.
  Future<void> remember() => _change(_remember);

  /// Forgets a machine, closing what was watching it and taking down any forward raised for it.
  ///
  /// Forgetting the one being acted on moves to another rather than leaving nothing selected: a
  /// frame with no machine behind it has nothing to say and no way to say why.
  ///
  /// A host's SSH files go with it once the list is saved, so the host set up again under its name, as once rebuilt, is
  /// not refused for them: only files still holding exactly its card's bytes are taken, and anything else stays. The
  /// wait for its forward to come down holds only this forget, never another change of the list.
  ///
  /// [withoutPorelo] says that Porelo was taken off it: it goes from the list though it is the only one, and this
  /// computer's own entry takes its place.
  Future<void> forget(Machine machine, {bool withoutPorelo = false}) async {
    var forgotten = false;
    await _change(() async => forgotten = await _forget(machine, withoutPorelo: withoutPorelo));
    if (!forgotten || machine.hostCard == null) return;
    try {
      await tunnels.dropAndUnpublish(machine);
    } on Object catch (error) {
      // Forgotten all the same: files that cannot be taken stay, and the next setup under its name names them.
      windowLog.warn(
        'The SSH files of ${machine.name} stay where they are: $error',
        sent: 'The SSH files of a forgotten machine could not be taken.',
        error: error,
      );
    }
  }

  /// Ends this computer's connection and keeps the entry, marked, so that nothing raises it again.
  Future<void> disconnect(Machine machine) => _change(() => _mark(machine, disconnected: true));

  /// Connects to an entry that was disconnected.
  Future<void> reconnect(Machine machine) => _change(() => _mark(machine, disconnected: false));

  /// Keeps [login] as the one that becomes root on [machine], which is connected to anew.
  Future<void> keepRootLogin(Machine machine, String login) => _change(() async {
    final at = _machines.indexOf(machine);
    if (at < 0 || machine.rootLogin == login) return;
    await _becomes(machine, machine.withRootLogin(login));
  });

  Future<void> _mark(Machine machine, {required bool disconnected}) async {
    final old = _machines.where((each) => each.name == machine.name).firstOrNull;
    if (old == null || old.disconnected == disconnected || old.isThisComputer || old.isAlwaysListed) return;
    _raiseHolds.remove(machine.name);
    await _becomes(old, old.withDisconnected(disconnected));
  }

  Future<void> _becomes(Machine old, Machine next) async {
    final at = _machines.indexOf(old);
    _watching.remove(old.name)?.dispose();
    try {
      await tunnels.dropAndUnpublish(old);
    } on Object {
      // Watched again as it was, rather than listed and never watched.
      _open(old);
      _notify();
      rethrow;
    }
    _machines[at] = next;
    _open(next);
    await _remember();
    _notify();
  }

  /// Whether [machine] was taken off the list.
  Future<bool> _forget(Machine machine, {bool withoutPorelo = false}) async {
    // Only the entry as it was asked for: one changed meanwhile, as by a disconnect, stays, and so does what watches it.
    if (!_machines.contains(machine)) return false;
    _raiseHolds.remove(machine.name);
    if (_machines.length == 1) {
      if (machine.kind != 'host' && !withoutPorelo) return false;
      await _add(Machine.local());
    }
    final at = _machines.indexOf(machine);
    final selected = _selected;
    _machines.removeAt(at);
    _watching.remove(machine.name)?.dispose();
    unawaited(tunnels.dropFor(machine));
    if (_selected == machine.name) _selected = _machines.first.name;
    try {
      await _remember();
    } on Object {
      // Still stored, so still listed and watched: gone from here alone, it would be back at the next start.
      _machines.insert(at, machine);
      _selected = selected;
      _open(machine);
      _notify();
      rethrow;
    }
    _notify();
    // Another machine may be listed under the name later: neither this one's port nor the person's name there is its.
    await _settings.forgetHomeserver(machine.name);
    await _settings.rememberChatName(machine.name, null);
    return true;
  }

  /// Chooses which machine actions land on.
  void select(Machine machine) {
    if (_selected == machine.name) return;
    _selected = machine.name;
    _notify();
  }

  final Set<String> _raisingAgain = <String>{};

  final DateTime Function() _now;
  final Duration _retryAfter;
  final bool Function(Machine) _relaysBySsh;

  static bool _relaysBySshHere(Machine machine) => machine.relay?.kind == 'ssh';

  /// How long a machine waits after an ssh connection of its own came to nothing.
  ///
  /// sshd counts each connection from an address that does not log in, and past a score refuses them
  /// all for a while. A window asking every few seconds keeps a machine shut that would have opened
  /// again by itself. What a person presses goes at once, whatever this says.
  static const firstRaiseWait = Duration(seconds: 30);

  /// The longest it waits.
  static const longestRaiseWait = Duration(minutes: 5);
  final Map<String, ({DateTime until, Duration wait})> _raiseHolds = {};

  /// Whether [machine]'s server answered with another host key than its card names: only the person has it tried again,
  /// as what answers there may be somebody else's.
  bool _refusedForItsKey(Machine machine) => tunnels.of(machine)?.anotherHostKey ?? false;

  /// The words to say while [machine] waits, or null if it may try now.
  String? _raiseHeld(Machine machine) {
    if (tunnels.of(machine)?.state == TunnelState.up) _raiseHolds.remove(machine.name);
    final hold = _raiseHolds[machine.name];
    final raising = _raisingAgain.contains(machine.name);
    if (!raising && (hold == null || !_now().isBefore(hold.until))) return null;
    final said = tunnels.of(machine)?.problem;
    return '${said ?? 'The machine did not answer.'} This computer tries again by itself, within five minutes, and Connect tries now.';
  }

  /// Notes how a raise of [machine] ended. Waiting for a key in the agent starts no connection.
  void _raiseEnded(Machine machine, {required bool up}) {
    final state = tunnels.of(machine)?.state;
    // Nor does a Lima VM that is stopped, or whose other key was refused.
    final notNow = tunnels.of(machine)?.notNow != null;
    if (up || state == TunnelState.up || state == TunnelState.waitingForKey || notNow) {
      _raiseHolds.remove(machine.name);
    } else {
      final last = _raiseHolds[machine.name]?.wait;
      final wait = last == null
          ? firstRaiseWait
          : last * 2 > longestRaiseWait
          ? longestRaiseWait
          : last * 2;
      _raiseHolds[machine.name] = (until: _now().add(retryWait(wait, machine: machine.name)), wait: wait);
    }
  }

  /// Completes once this computer's own machine gave its factors and account settings, or the list is let go, so what
  /// follows them from the start (what a building block starts, the records dropped for their age) waits for them.
  Future<void> untilLocalLimitsAsked() => _localLimits.future;

  /// Says that this account's settings were asked for without a daemon of this computer, which has none: nothing waits
  /// for its answer any more, and a value that could not be read stays unknown.
  void settingsAskedWithoutPorelo() {
    if (!_localLimits.isCompleted) _localLimits.complete();
  }

  final Completer<void> _localLimits = Completer<void>();

  /// [untilLocalLimitsAsked], or now while this computer's own machine is a stopped distribution: it is not started to be
  /// asked, and gives them once it runs again.
  Future<void> untilLocalLimitsAskedOrStopped() => Future.any([_localLimits.future, _localStopped.future]);
  var _localStopped = Completer<void>();

  void _seeWhetherStopped(FleetModel local) {
    final stopped = local.notNow?.stopped ?? false;
    if (stopped == _localStopped.isCompleted) return;
    stopped ? _localStopped.complete() : _localStopped = Completer<void>();
  }

  // What the entry of a Mac itself says at each try: why no VM was found, looked for anew from the second try on, since
  // the look that opened it just failed.
  Future<String?> Function() _lookedForTheVm() {
    var first = true;
    return () async {
      if (_lookProblem != null && !first) await lookForThisComputer();
      first = false;
      if (_lookProblem case final problem?) throw NotNow(problem);
      return null;
    };
  }

  void _open(Machine machine) {
    // Whatever changes the list meanwhile, [whileTakenOff] opens it once that ended.
    if (takingOff(machine)) return;
    // This computer's own machine gives the factors of every limit tied to no machine.
    if (machine.isAlwaysListed) machineLimits.local = machine.name;
    final fleet = FleetModel(
      _reach(machine),
      noProject: machine.serverOnly,
      machine: machine.name,
      retryAfter: _retryAfter,
      onRemoved: (task) {
        unawaited(_settings.forgetRemovedTask(machine.name, task));
        removeDraftCopies(machine.name, task);
      },
      mayPrepareOnItsOwn: () {
        if (_refusedForItsKey(machine)) throw tunnels.of(machine)!.notNow!;
        final relay = _relaysBySsh(machine);
        if (!machine.keepsOneConnection && !relay) return null;
        final held = _raiseHeld(machine);
        // A relay's connection is the opening itself, so its try is counted before it goes.
        if (held == null && relay) _raiseEnded(machine, up: false);
        return held;
      },
      prepareConnection: controlsVm(machine)
          ? () async {
              final state = await readVm(machine);
              if (!state.running) {
                throw NotNow(
                  '${machine.isLima ? machine.vm : machine.distribution} is stopped. '
                  'Start it from its machine page. Its files and settings stay.',
                  stopped: true,
                );
              }
              if (!machine.isLima) return null;
              final up = await tunnels.raiseFor(machine);
              _raiseEnded(machine, up: up);
              if (tunnels.of(machine)?.notNow case final notNow?) throw notNow;
              if (up) await tunnels.refuseWithoutDaemon(machine);
              return up ? null : tunnels.of(machine)?.problem ?? 'The VM could not be reached. Try again.';
            }
          : _vmIsThisComputer && _isTheMacItself(machine)
          ? _lookedForTheVm()
          : !machine.keepsOneConnection
          ? null
          : () async {
              final up = await tunnels.raiseFor(machine);
              _raiseEnded(machine, up: up);
              if (tunnels.of(machine)?.notNow case final notNow?) throw notNow;
              if (up && machine.isLima) await tunnels.refuseWithoutDaemon(machine);
              if (up) return null;
              return machine.whyNotReachableHere ?? tunnels.of(machine)?.problem ?? 'The machine could not be reached.';
            },
      hostConnection: machine.hostCard == null
          ? null
          : () => switch (tunnels.of(machine)?.state) {
              TunnelState.up =>
                tunnels.of(machine)?.vaultState == HostUnlockState.waitingForKey
                    ? HostReachability.waitingForKey
                    : HostReachability.reached,
              TunnelState.waitingForKey => HostReachability.waitingForKey,
              _ => HostReachability.notReached,
            },
      hostRefusal: machine.hostCard == null
          ? null
          : () => tunnels.of(machine)?.problem ?? tunnels.of(machine)?.vaultProblem,
    );
    if (machine.isAlwaysListed) {
      unawaited(
        fleet.untilLimitsAsked().then((_) {
          if (!_localLimits.isCompleted) _localLimits.complete();
        }),
      );
    }
    // Not simply `_notify`: a managed machine that stops answering is a forward that dropped, and
    // nobody should have to ask for it to come back.
    fleet.addListener(() {
      if (machine.isAlwaysListed) _seeWhetherStopped(fleet);
      _notify();
      if (fleet.reachability == Reachability.connected) _raiseHolds.remove(machine.name);
      if (fleet.reachability == Reachability.unreachable) {
        // A card's asked try has raised already, in its connect; a forward's raise is this one.
        final asked = fleet.takeAskedTry() && !machine.keepsOneConnection;
        unawaited(raiseAgainIfNeeded(machine, asked: asked));
      }
    });
    _watching[machine.name] = fleet;
    if (_automaticRetriesPaused) fleet.pauseAutomaticRetry();
    unawaited(_openAndConnect(machine, fleet));
  }

  /// Raises the way in, if this interface owns it, and then connects.
  ///
  /// A machine somebody else forwarded goes straight to connecting: [Tunnels.raiseFor] answers
  /// true for it without starting anything.
  Future<void> _openAndConnect(Machine machine, FleetModel fleet) async {
    if (machine.disconnected) return;
    // A server with no project has nothing to raise: its fleet's connect only says so.
    if (machine.serverOnly) return fleet.connect();
    if (machine.kind == 'host' && machine.hostCard == null && machine.identity.isNotEmpty) {
      return;
    }
    if (!machine.keepsOneConnection) _raiseEnded(machine, up: await tunnels.raiseFor(machine));
    // That was this opening's raise; a kept connection's is in the connect, which goes as asked.
    await fleet.connect(onItsOwn: !machine.keepsOneConnection);
    _notify();
    await _askWhichNode(machine, fleet);
  }

  /// Asks a machine which node it is, once it is answering.
  ///
  /// **Two entries can be one node and nothing else can tell.** A hostname has many spellings, and
  /// a socket somebody else forwarded looks nothing like a tunnel this interface raised to the
  /// same place — so this is asked rather than worked out. What it prevents is not cosmetic: the
  /// same node twice delivers every clearance question twice, and answering one leaves the other
  /// on screen until it expires.
  Future<void> _askWhichNode(Machine machine, FleetModel fleet) async {
    // **Only a machine that answered.** Asking one that never opened raises a state error rather
    // than a disconnection — it is a question about a socket that was never there, not a socket
    // that went away.
    if (_disposed || fleet.reachability != Reachability.connected || !fleet.offers(PoreloFunction.machine)) return;
    try {
      final id = await fleet.backend.node();
      if (_disposed) return;
      // Recorded as it came, empty included. **The rule that empty is not an identity lives in
      // one place** — the comparison, where it means something — because a second copy of it here
      // would cover for that one and leave both untested. Found by mutation: removing the guard
      // in `sameNodeAs` broke nothing while this one stood.
      _nodes[machine.name] = id;
      _notify();
    } on DaemonRefusal {
      // Refused by name: absence again, never an identity made up here.
    } on Disconnected {
      // It stopped answering. Nothing to record, and nothing worth saying about it here: the
      // machine already reads as unreachable.
    } on FeatureNotSupported {
      // A daemon older than the method. Absence is the honest state, and the alternative — an
      // empty id kept as a value — would report every such machine as the same node.
    }
  }

  /// Raises a dropped forward again and reconnects over it.
  ///
  /// Without being asked: a forward that goes away is not a decision anybody made. Only for one
  /// this interface raised, and only for a machine that is not answering — a working connection
  /// is never disturbed to check on the thing underneath it.
  Future<void> raiseAgainIfNeeded(Machine machine, {bool asked = false}) async {
    // A Lima VM is asked after by its fleet's own tries, which raise what dropped.
    if (machine.disconnected || machine.isLima || leftAlone(machine)) return;
    // This computer's own distribution too; another one is asked after here, so it is reached again once it runs.
    if (controlsVm(machine) && stoppedVm(machine)) return;
    if (!asked && (_refusedForItsKey(machine) || _raiseHeld(machine) != null)) return;
    if (machine.kind == 'host' && machine.hostCard == null && machine.identity.isNotEmpty) {
      return;
    }
    if (!tunnels.manages(machine)) return;
    final fleet = _watching[machine.name];
    if (fleet == null || fleet.reachability == Reachability.connected) return;
    // Reconnecting moves the fleet, which notifies, which lands back here. One at a time per
    // machine, or a forward that cannot be raised becomes a loop that never stops trying.
    if (!_raisingAgain.add(machine.name)) return;
    try {
      await tunnels.raiseAgainIfItDropped(machine);
      final up = tunnels.of(machine)?.state == TunnelState.up;
      _raiseEnded(machine, up: up);
      if (up) await fleet.connect();
    } finally {
      _raisingAgain.remove(machine.name);
    }
    _notify();
  }

  /// Takes down every forward this interface raised.
  ///
  /// Closing the window leaves nothing running and no socket behind — and touches nothing
  /// somebody else raised, because nothing of theirs is in [tunnels].
  Future<void> letGoOfTheTunnels() async {
    await lima.endPending();
    await tunnels.dropEverything();
  }

  Future<void> _remember() => _settings.rememberMachines(<Machine>[
    for (final machine in _machines)
      // The entry naming no distribution is never stored: it stands only until one is found.
      if (!_passing.contains(machine.name) && !(machine.kind == 'wsl' && machine.distribution.isEmpty)) machine,
  ]);

  void _notify() {
    if (_disposed) return;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(lima.endPending());
    if (!_localLimits.isCompleted) _localLimits.complete();
    for (final fleet in _watching.values) {
      fleet.dispose();
    }
    _watching.clear();
    super.dispose();
  }
}

/// Every project on [machine], with its permanent default before the daemon's first answer; on one that offers no
/// projects of its own, default only where the machine lists it.
List<ProjectOnScreen> projectsOnMachine(Machines machines, Machine machine) {
  final local = machines.all.contains(machine)
      ? machines.watching(machine)?.projects ?? <ProjectOnScreen>[]
      : <ProjectOnScreen>[];
  final projects = <String, ProjectOnScreen>{for (final project in local) project.name: project};
  if (!machines.lacksPorelo(machine) &&
      hasPart(machines.all.contains(machine) ? machines.watching(machine) : null, MachinePart.defaultProject)) {
    projects.putIfAbsent(
      defaultProject,
      () => ProjectOnScreen(project: const Project.named(defaultProject), tasks: const []),
    );
  }
  return projects.values.toList();
}

/// The machines watched, with this computer always among them.
List<Machine> listedMachines(Machines machines) {
  final all = <Machine>[...machines.all];
  final local = Machine.local();
  if (desk.isWindows) {
    if (!all.any((machine) => machine.isAlwaysListed)) all.add(local);
  } else if (!all.any(
    // Names tell machines apart, in the side bar too: one already named so is not joined by a second.
    (machine) => machine.socketPath == local.socketPath && !machine.needsATunnel || machine.name == local.name,
  )) {
    all.add(local);
  }
  return all;
}
