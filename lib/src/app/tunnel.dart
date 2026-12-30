import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:porelo_contracts_wire/wire.dart' show BrokenAnswer, ContractError;
import 'package:porelo_host/porelo_host.dart'
    show HostCardSsh, HostFileWriter, HostFilesRefused, HostPortInUse, unixSocketPathLimit, withEmptySshConfig;

import 'desk.dart';
import 'host_keys.dart' show cardKeyRefusal;
import 'lima.dart';
import 'service_forward.dart' show daemonAnswersIn;
import 'machines.dart';
import 'connections.dart' show onTheMachine;
import 'run_here.dart' show Ran;
import 'login_forward.dart' show ForwardRefused, PortInUse;
import 'settings.dart';
import 'own_sockets.dart';
import 'fleet_backend.dart';
import 'forward_records.dart';
import 'host_logins.dart';
import 'loopback_carrier.dart';
import 'person_only_relay.dart';
import 'owned_process.dart';
import 'windows_vault_unlock.dart' show WindowsHostUnlocker, hostUnlockerHere;
import '../wire/backend.dart' show NotNow;
import '../wire/daemon_connection.dart';
import '../wire/info.dart';
import '../wire/limit_factors.dart';
import 'tunnel/handshake.dart';
import 'tunnel/process.dart';
import 'tunnel/remote_control.dart';
import 'tunnel/ssh_command.dart';

export 'tunnel/process.dart' show ConnectToSocket, SocketProbe, TunnelState, connectToSocket, probeSocket;
export 'tunnel/remote_control.dart' show Started;
export 'tunnel/ssh_command.dart' show keySshWouldUse, whySshRefused;

/// One supervised SSH connection this interface raised and owns.
///
/// Imported cards use a private master shared by the host's services and commands, and a Lima VM one of its own.
/// Other SSH machines retain their independent daemon forward. Batch mode prevents
/// prompts; no private key or secret enters this transport. Only owned processes
/// and endpoints are removed when the window closes.
class Tunnel {
  /// Constructor taking which machine to reach.
  ///
  /// [start] is injectable so this can be proven without a remote host: a stand-in that creates
  /// the socket and stays up, or one that fails the way `ssh` fails, exercises every path here.
  Tunnel(
    this.machine, {
    Settings? settings,
    this.freeMatrixPort,
    Future<Process> Function(List<String> command)? start,
    Future<ProcessResult> Function(List<String> command)? run,
    Duration appears = const Duration(seconds: 10),
    Duration explains = const Duration(seconds: 5),
    this.onChanged,
    this.keyAvailable,
    HostUnlocker? unlocker,
    this.portsAvailable,
    this.messengerSocket,
    this.writer,
    this.configEnvironment,
    this.awaitsAdmission,
    this.onTurnedAway,
    ForwardRecords? records,
    ConnectToSocket? connect,
    CarrierBudget? budget,
    this.bindLoopback,
    Lima? lima,
    ProcessTable? processes,
  }) : _settings = settings ?? Settings(MemorySettingsStore()),
       _lima = lima ?? Lima(),
       _processes = processes ?? ProcessTable.of(Platform.operatingSystem),
       _ownRecords = records,
       _connect = connect ?? connectToSocket,
       _launch = start ?? _runIt,
       _tighten = run ?? _runAndWait,
       _bindsWithin = appears,
       _explainsWithin = explains,
       _unlocker = unlocker ?? hostUnlockerHere(environment: configEnvironment),
       _budget = budget ?? CarrierBudget();

  final Settings _settings;
  final Lima _lima;
  final ProcessTable _processes;

  /// Why a Lima VM, or a server with another host key than its card names, is not to be reached now, as the last raise
  /// found it; null for any other end.
  NotNow? get notNow => anotherHostKey ? const NotNow(cardKeyRefusal, anotherKey: true) : _notNow;
  NotNow? _notNow;

  /// The uid of the account a Lima VM's connection logs in as, known while it is up.
  int? get limaUid => state == TunnelState.up ? _limaUid : null;
  int? _limaUid;

  // The ssh.config Lima wrote for the VM, as the last raise found it.
  String? _limaConfig;

  /// How a free Matrix endpoint is selected, injectable without binding test ports by number.
  final Future<int> Function()? freeMatrixPort;

  /// The local port this card's Matrix forward holds, or will try from its saved record on its next raise; null for a
  /// machine with no card or a card with no homeserver, whose saved record, if any, is not this tunnel's.
  int? get matrixHere => machine.hostCard?.matrixPort == null
      ? null
      : _matrixHere ??
            _settings.homeservers.where((each) => each.machine == machine.name).firstOrNull?.here ??
            machine.hostCard!.matrixPort;
  int? _matrixHere;

  /// The local public-key availability check, without agent forwarding.
  final Future<bool> Function(HostCardSsh)? keyAvailable;

  /// How the carrier binds a card's port on Windows, injectable for tests; null for the exclusive bind.
  final BindLoopback? bindLoopback;

  final ForwardRecords? _ownRecords;

  final ConnectToSocket _connect;

  // The socket file this tunnel's ssh made at the socket path, held since its process was seen listening through it:
  // only that one is removed, never a socket put there after it nor a file.
  HeldSocket? _made;

  // Read when it is used: the run's records exist only once it took charge of the window.
  ForwardRecords? get _records => _ownRecords ?? forwardRecords;

  /// The fixed-port preflight, injectable without changing endpoint selection.
  final Future<void> Function(HostCardSsh)? portsAvailable;

  /// The local messenger socket, present only while the messenger needs a return path.
  final String? messengerSocket;

  /// The private public-file publisher.
  final HostFileWriter? writer;

  /// The platform config environment, injectable for isolated tests.
  final Map<String, String>? configEnvironment;
  final HostUnlocker _unlocker;

  /// What the connections carried on Windows may spend, shared with every card of the window.
  final CarrierBudget _budget;

  /// On Windows, the one place that counts the logins to the card's host.
  late final _logins = HostLogins(
    machine.name,
    machine.host,
    _budget,
    card: machine.hostCard,
    start: (program, arguments) => _launch([program, ...arguments]),
  );

  /// On Windows, the card's ports the window holds itself, from the first raise until [drop].
  LoopbackCarrier? _carrier;

  /// On Linux, the card's ports the window holds itself, from the first raise until [drop], relaying only the person's
  /// own connections to the sockets its master listens on.
  PersonOnlyRelay? _relay;

  /// The vault refusal beside an SSH-reached host, independent of daemon readiness.
  String? vaultProblem;

  /// On Windows, why the last connection to one of the card's services was refused by the host, or null.
  String? serviceProblem;

  /// Core's last public vault result, separate from SSH readiness.
  HostUnlockState? vaultState;

  // The card's or the Lima VM's endpoints its master made, by path, seen listening through it once it answered: only
  // these are removed.
  final Map<String, HeldSocket> _ownEndpoints = {};

  /// The machine this forwards to.
  final Machine machine;

  final Future<Process> Function(List<String> command) _launch;
  final Future<ProcessResult> Function(List<String> command) _tighten;
  final Duration _bindsWithin;
  final Duration _explainsWithin;

  // As this machine's factors make them, read where they are used, so a factor read since applies.
  Duration get _untilItBinds => machineWait(_bindsWithin, machine: machine.name);
  Duration get _untilExplained => machineWait(_explainsWithin, machine: machine.name);

  /// Lets the owner show a dropped forward and any later refusal explanation.
  final VoidCallback? onChanged;
  int get _generation => _raise;
  // Whoever ends a raise or begins another takes the login its question waits for along.
  set _generation(int next) {
    _raise = next;
    _asking?.complete();
    _asking = null;
  }

  int _raise = 0;
  Completer<void>? _asking;

  Process? _process;
  bool _wanted = false;

  /// Where it has got to.
  TunnelState state = TunnelState.idle;

  /// What the transport said, when it could not be raised. Null when nothing is wrong.
  ///
  /// Explained where [whySshRefused] can tell, else **`ssh`'s own words**: *"Host key verification
  /// failed"* and *"Connection refused"* send somebody to different places. While [admitting], the words of waiting
  /// for the machine instead, and its refusal again once that wait has passed, whether or not it was asked since.
  String? get problem => admitting ? admissionWords : _problem;

  set problem(String? value) {
    _problem = value;
    _turnedAway = false;
    _filesInTheWay = false;
    _anotherHostKey = false;
  }

  String? _problem;

  /// Whether the last raise met a server with another host key than its card names: nothing raises it again by itself.
  bool get anotherHostKey => _anotherHostKey && state != TunnelState.up;
  bool _anotherHostKey = false;

  /// Whether the last raise stopped on SSH files in the card's place that this window did not write as they stand, as
  /// an earlier setup's pin of an older host key: the machine itself was never tried.
  bool get filesInTheWay => _filesInTheWay && state != TunnelState.up;
  bool _filesInTheWay = false;

  /// Whether the machine's sshd turned this account or its key away at the last raise.
  bool get turnedAway => _turnedAway && state != TunnelState.up;
  bool _turnedAway = false;

  /// How long after Prepare the machine may take to make the person's account: its follow runs every five minutes.
  static Duration get admissionWait => machineWait(const Duration(minutes: 5));

  /// The words while a machine just prepared has not yet made the person's account. It is not a refusal: the
  /// machine makes it on its first follow, which runs within five minutes of Prepare.
  static const admissionWords = 'Waiting for the machine to admit you (its first follow, up to 5 min)';

  /// Whether it was turned away while the machine may still not have made the person's account.
  bool get admitting => turnedAway && (awaitsAdmission?.call() ?? false);

  /// Whether the machine was prepared so lately that it may not yet have made the person's account.
  final bool Function()? awaitsAdmission;

  /// Told when the machine turned this account or its key away.
  final VoidCallback? onTurnedAway;

  /// How many times it has been raised, so a re-raise is observable.
  int raised = 0;

  /// The command that raises it.
  List<String> get command => machine.isLima
      ? limaCommand(machine, _limaConfig ?? 'ssh.config')
      : sshCommand(machine, messengerSocket: messengerSocket, matrixHere: matrixHere);

  /// The command that carries one connection of [role] to [machine]'s card host on Windows.
  static List<String> carryCommand(Machine machine, CarriedRole role, {required String marker}) =>
      carryRoleCommand(machine, role, marker: marker);

  /// Raises it, and waits until the socket is there or the transport says why not.
  Future<void> raise() async {
    if (desk.isMac) Machine.makeSocketFolderOnMac(machine.socketPath);
    if (machine.hostCard != null) return _raiseCard();
    if (machine.isLima) return _raiseLima();
    // Before any folder check or ssh: an empty path is no endpoint, and its folder would be read as nonsense.
    if (machine.socketPath.isEmpty) {
      state = TunnelState.down;
      problem =
          '${machine.name} has no socket for its local end, so no endpoint can be made: set socket in frontend.json';
      return;
    }
    // Before the probe: a connect to a path no socket can have fails in a way that proves nothing about the endpoint.
    final bytes = socketPathBytes(machine.socketPath);
    if (bytes > unixSocketPathLimit) {
      state = TunnelState.down;
      problem =
          'the local end ${machine.socketPath} is $bytes bytes long, more than the $unixSocketPathLimit a unix socket '
          'path may have; a shorter path, such as from a shorter machine name or runtime folder, makes it fit';
      return;
    }
    final generation = ++_generation;
    _wanted = true;
    if (state != TunnelState.down && state != TunnelState.waitingForKey) problem = null;
    state = TunnelState.raising;

    // Our own previous process first. A re-raise while the old `ssh` is still alive would
    // otherwise meet its socket below and refuse it as somebody else's.
    await _stopWhatWeStarted();
    if (generation != _generation) return;
    _removeWhatWeMade();

    // **A socket that answers belongs to somebody.** It may be another program of this user that
    // happens to sit at that path, and taking its endpoint away to put ours there would break it
    // silently. Refused instead, and said. Told apart by connecting, exactly as
    // [OneInstance.take] tells its own leftover from a running interface.
    var found = await probeSocket(machine.socketPath, _connect);
    if (generation != _generation) return;
    // Unless it is the very forward a run of this interface left behind when it ended without asking.
    if (found != SocketProbe.nobody &&
        (_records?.endLeftovers((line) => forwardsSocket(line, machine.socketPath)) ?? false)) {
      // A monotonic deadline, each probe capped by what is left of it: a probe that hangs cannot stretch the wait.
      final waited = Stopwatch()..start();
      // The last probe may have only milliseconds left: one that ran out of them does not unsay an answer seen.
      var answered = found == SocketProbe.answers;
      while (found != SocketProbe.nobody && waited.elapsed < leftoverEnds) {
        found = await probeSocket(machine.socketPath, _connect, within: _leftOf(waited, const Duration(seconds: 1)));
        if (found == SocketProbe.answers) answered = true;
        if (found != SocketProbe.nobody) {
          await Future<void>.delayed(_leftOf(waited, pollEvery(const Duration(milliseconds: 100))));
        }
      }
      if (generation != _generation) return;
      if (found == SocketProbe.unknown && answered) found = SocketProbe.answers;
    }
    if (found != SocketProbe.nobody) {
      state = TunnelState.down;
      problem = found == SocketProbe.answers
          ? 'something is already serving ${machine.socketPath}, and it was left alone'
          : 'whether something serves ${machine.socketPath} could not be told, and it was left alone';
      return;
    }

    // Only where nobody else can put a file is what is found there later told apart; anywhere else it is not raised.
    if (Platform.isWindows ? null : whyNotInOwnDirectory(machine.socketPath) case final why?) {
      state = TunnelState.down;
      problem = '$why, so no endpoint is made there';
      return;
    }

    // ssh refuses to bind a path that already exists. A socket left by a run that died is a leftover nobody holds, and
    // the alternative is a machine that can never be opened again without somebody knowing to delete a file they have
    // never heard of. Anything else there - a file, a socket somebody still holds - is not this window's to remove.
    if (FileSystemEntity.typeSync(machine.socketPath, followLinks: false) != FileSystemEntityType.notFound) {
      await removeLeftover(machine.socketPath, connect: _connect);
      if (generation != _generation) return;
      if (FileSystemEntity.typeSync(machine.socketPath, followLinks: false) != FileSystemEntityType.notFound) {
        state = TunnelState.down;
        problem = 'something that is no leftover of this window is at ${machine.socketPath}, and it was left alone';
        return;
      }
    }

    final stopped = Completer<void>();
    try {
      final line = command;
      final process = await _launch(line);
      if (generation != _generation) {
        process.kill();
        return;
      }
      _process = process;
      raised++;
      // Recorded so that a run ended without asking leaves a forward the next one can prove was its own.
      final records = _records?..record(process.pid, line);
      // Collected as one future rather than read line by line, because **the process can exit
      // before a subscription has delivered anything**: `ssh` prints one line and dies, and the
      // first version of this reported "exit code 255" with the sentence still in the pipe.
      final saying = process.stderr.transform(utf8.decoder).transform(const LineSplitter()).toList();
      unawaited(
        process.exitCode.then((code) async {
          records?.forget(process.pid);
          await _itEnded(code, saying, generation);
          if (!stopped.isCompleted) stopped.complete();
        }),
      );
    } on ProcessException catch (ex) {
      if (generation != _generation) return;
      state = TunnelState.down;
      problem = ex.message;
      return;
    }

    final by = DateTime.now().add(_untilItBinds);
    while (DateTime.now().isBefore(by)) {
      // The state and the words are both set before this completes, so there is nothing to race.
      if (generation != _generation || stopped.isCompleted) return;
      if (state == TunnelState.down) {
        await stopped.future;
        return;
      }
      if (await _tookWhatItBound(generation)) return;
      await Future<void>.delayed(pollEvery(const Duration(milliseconds: 50)));
    }
    // Up, and nothing bound. Said as a wait rather than as a refusal, because it is neither a
    // rejection by the far end nor a fault anybody can name.
    if (generation != _generation) return;
    if (state == TunnelState.down) {
      await stopped.future;
      return;
    }
    state = TunnelState.down;
    problem = 'The connection was not ready within ${_untilItBinds.inSeconds} seconds.';
    // Its ssh is left to go on, so a machine that was only starting is reached once it binds after all.
    unawaited(_upOnceItBinds(generation, stopped));
  }

  /// Takes the endpoint the ssh of raise [generation] binds after the wait, for as long as that ssh is this tunnel's.
  Future<void> _upOnceItBinds(int generation, Completer<void> stopped) async {
    while (true) {
      await Future<void>.delayed(pollEvery(const Duration(milliseconds: 500)));
      if (generation != _generation || stopped.isCompleted || _process == null) return;
      if (!await _tookWhatItBound(generation)) continue;
      if (generation == _generation) onChanged?.call();
      return;
    }
  }

  /// Whether the raise [generation] has its end: its own ssh listens at the socket path, so it is up, or was taken down
  /// since others could read it, or a newer raise took its place.
  Future<bool> _tookWhatItBound(int generation) async {
    // A *socket*, not merely a file. Anything left at that path would otherwise read as a
    // working forward — which is exactly what a leftover from a run that died looks like.
    // Ours only once its process is seen listening there: a socket somebody else put at the path is waited past.
    if (_process case final process?
        when _made == null &&
            FileSystemEntity.typeSync(machine.socketPath, followLinks: false) == FileSystemEntityType.unixDomainSock) {
      _made = madeBy(process.pid, machine.socketPath);
    }
    if (_made != null) {
      final ownerOnly = await _ownerOnly();
      if (generation != _generation) return true;
      if (!ownerOnly) {
        // The one property of the transport that can be checked from here, and it is the one
        // the requirement names. A forward anybody on the machine can read is not the thing
        // that was asked for, so it is taken down rather than reported as working.
        await _stopWhatWeStarted();
        _removeWhatWeMade();
        state = TunnelState.down;
        problem = 'the endpoint could not be made readable by nobody but you';
        return true;
      }
      problem = null;
      state = TunnelState.up;
      return true;
    }
    return false;
  }

  /// Raises the one connection to a Lima VM and, over it, the socket its daemon answers at here.
  ///
  /// Where the VM is and on which port is asked of Lima each time, since the port changes at each start of the VM. The
  /// connection is up only once this very ssh was seen making both sockets, and it is never one Lima keeps.
  Future<void> _raiseLima() async {
    final generation = ++_generation;
    _wanted = true;
    if (state != TunnelState.down) problem = null;
    state = TunnelState.raising;
    void down(String words, {NotNow? notNow}) {
      state = TunnelState.down;
      problem = words;
      _notNow = notNow;
    }

    try {
      await _stopWhatWeStarted();
      if (generation != _generation) return;
      _clearOwnedCardEndpoints();
      if (machine.whyNotReachableHere case final why?) return down(why);
      final control = machine.controlSocket!;
      final endpoints = [control, machine.socketPath];
      for (final endpoint in endpoints) {
        if (Platform.isWindows ? null : whyNotInOwnDirectory(endpoint) case final why?) {
          return down('${machine.name} cannot connect: $why.');
        }
        HostCardSsh.checkLocalSocket(endpoint);
      }
      final vm = await _lima.running(machine.vm);
      if (generation != _generation) return;
      _limaConfig = vm.sshConfig;
      await _endOrphanedLima(control);
      for (final endpoint in endpoints) {
        if (generation != _generation) return;
        if (FileSystemEntity.typeSync(endpoint, followLinks: false) == FileSystemEntityType.notFound) continue;
        if (!await removeLeftover(endpoint, connect: _connect)) {
          return down('${machine.name} cannot connect: something is at $endpoint, and it was left alone.');
        }
      }
      if (generation != _generation) return;
      File(machine.limaKnownHosts).writeAsStringSync('${limaKeyAlias(machine)} ${machine.hostKey}\n', flush: true);
      final process = await _launch(command);
      if (generation != _generation) {
        await stopOwnedProcess(process);
        return;
      }
      _process = process;
      _mastersHere[control] = this;
      raised++;
      unawaited(process.stdout.drain<void>());
      final saying = process.stderr.transform(utf8.decoder).transform(const LineSplitter()).toList();
      final ended = process.exitCode.then((code) async {
        if (identical(_process, process)) _mastersHere.remove(control);
        await _itEnded(code, saying, generation);
      });
      unawaited(ended);
      final by = DateTime.now().add(_untilItBinds);
      bool goesOn() => generation == _generation && state == TunnelState.raising;
      // [what] made by this ssh, held; null where the time ran out or the raise is over.
      Future<HeldSocket?> madeHere(String what) async {
        while (goesOn() && DateTime.now().isBefore(by)) {
          if (FileSystemEntity.typeSync(what, followLinks: false) == FileSystemEntityType.unixDomainSock) {
            if (madeBy(process.pid, what) case final made?) return made;
          }
          await Future<void>.delayed(pollEvery(const Duration(milliseconds: 50)));
        }
        return null;
      }

      // Over the control socket only once it is proven this ssh's: a client talks to whatever listens there.
      if (await madeHere(control) case final made?) _ownEndpoints[control] = made;
      if (goesOn() && _ownEndpoints.containsKey(control)) {
        final asked = await _tighten(loginUidCommand(machine)).timeout(_untilExplained);
        if (!goesOn()) return;
        final uid = asked.exitCode == 0 ? int.tryParse('${asked.stdout}'.trim()) : null;
        if (uid == null) return down('${machine.vm} did not say which account this window logs in as.');
        // The name kept may be a service's or root's by now, whom nobody chose.
        if (machine.account.isNotEmpty && (uid < 1000 || uid >= 60000)) {
          return down(
            '${machine.account} of ${machine.vm} is no account of a person any more.',
            notNow: NotNow(
              '${machine.account} of ${machine.vm} is no account of a person any more.',
              otherAccount: true,
            ),
          );
        }
        _limaUid = uid;
        final told = await _tighten(limaForwardCommand(machine, limaDaemonSocket(uid))).timeout(_untilExplained);
        if (!goesOn()) return;
        if (told.exitCode != 0) return down('The connection to ${machine.vm} did not take the way to its Porelo.');
        if (await madeHere(machine.socketPath) case final made?) {
          _ownEndpoints[machine.socketPath] = made;
          if (!goesOn()) return;
          problem = null;
          _notNow = null;
          state = TunnelState.up;
          return;
        }
      }
      if (goesOn()) down('The connection to ${machine.vm} was not ready within ${_untilItBinds.inSeconds} seconds.');
    } on NotNow catch (refused) {
      if (generation == _generation) down(refused.message, notNow: refused);
    } on LimaRefused catch (refused) {
      if (generation == _generation) down('$refused');
    } on TimeoutException {
      if (generation == _generation) down('${machine.vm} did not answer in time over its connection.');
    } on HostFilesRefused catch (refused) {
      if (generation == _generation) down(refused.message);
    } on ProcessException {
      if (generation == _generation) down('ssh is not available on this computer.');
    } on FileSystemException {
      if (generation == _generation) {
        down('The files needed to connect to ${machine.vm} could not be prepared or cleaned up.');
      }
    } finally {
      if (generation == _generation && state == TunnelState.down) {
        await _stopWhatWeStarted();
        if (generation == _generation) _clearOwnedCardEndpoints();
      }
    }
  }

  /// Ends the connection an earlier run of this window left at [control] when it ended without asking, and no other.
  Future<void> _endOrphanedLima(String control) async {
    if (FileSystemEntity.typeSync(control, followLinks: false) != FileSystemEntityType.unixDomainSock) return;
    if (_mastersHere.containsKey(control) || !_leftByUs(control)) return;
    await _tighten([openSsh('ssh'), ...machine.loginSshOptions, '-O', 'exit', machine.host]).timeout(_untilExplained);
    for (var wait = 0; wait < 20 && await probeSocket(control, _connect) != SocketProbe.nobody; wait++) {
      await Future<void>.delayed(pollEvery(const Duration(milliseconds: 100)));
    }
  }

  /// Whether what listens at [control] is an ssh of this account that an earlier run of this window started for this
  /// very machine, with its configuration and its sockets: only such a one is ever asked to end. Another program's, or
  /// one whose arguments cannot be read, is left alone, and the raise then says that something is there.
  bool _leftByUs(String control) {
    final held = HeldSocket.at(control);
    final pid = held?.listenerPid();
    held?.release();
    final me = _processes.myUid;
    if (pid == null || me == null || _processes.ownerOf(pid) != me) return false;
    final arguments = _processes.argumentsOf(pid);
    return arguments != null && isMasterOf(machine, arguments, limaConfig: _limaConfig);
  }

  // A direct ssh bind can lose the preflight race. Keep the whole attempt inside the shared chooser so its own bind
  // refusal, as well as a busy preflight, retries another local Matrix port before the connection is called down.
  Future<void> _raiseCard() async {
    final card = machine.hostCard!;
    if (desk.isWindows || PersonOnlyRelay.here || card.matrixPort == null) return _raiseCardAttempt();
    var generation = ++_generation;
    _wanted = true;
    state = TunnelState.raising;
    try {
      await _settings.homeserverPorts.hold<int>(
        machine,
        card.matrixPort!,
        (here) async {
          _matrixHere = here;
          _matrixBindRefused = false;
          generation = ++_generation;
          await _raiseCardAttempt(attempt: generation, chooseMatrix: false);
          if (generation != _generation) throw const ForwardRefused('The machine is no longer watched.');
          if (_matrixBindRefused) throw PortInUse(machine, here);
          if (state != TunnelState.up) throw ForwardRefused(problem ?? 'The machine connection could not be reached.');
          return here;
        },
        // Only this very raise's own ssh, whose address could not be saved: a drop already ended it, and a newer raise
        // owns whatever runs now. Its exit then belongs to no raise, so it cannot overwrite why it was ended.
        release: (_) async {
          if (generation != _generation) return;
          generation = ++_generation;
          await _stopWhatWeStarted();
          _clearOwnedCardEndpoints();
        },
        wanted: () => _wanted && generation == _generation,
        freePort: freeMatrixPort,
      );
    } on ForwardRefused catch (refused) {
      if (generation != _generation) return;
      if (state != TunnelState.waitingForKey) state = TunnelState.down;
      // The attempt's own words, passed on by the throw above, stand with the reason it gave them.
      if (problem != refused.words) problem = refused.words;
    }
  }

  bool _matrixBindRefused = false;

  Future<void> _raiseCardAttempt({int? attempt, bool chooseMatrix = true}) async {
    final generation = attempt ?? ++_generation;
    final card = machine.hostCard!;
    final windows = desk.isWindows;
    _wanted = true;
    if (state != TunnelState.down && state != TunnelState.waitingForKey) problem = null;
    state = TunnelState.raising;
    // Nothing is carried while it is not up: what was carried before is closed, and what comes is closed at once.
    _carrier?.stopCarrying();
    serviceProblem = null;
    vaultProblem = null;
    vaultState = null;
    try {
      await _stopWhatWeStarted();
      await _unlocker.cancel(card.name);
      if (generation != _generation) return;
      _clearOwnedCardEndpoints();
      if (windows) return await _raiseOnWindows(generation, card);
      HostCardSsh.checkLocalSocket(machine.socketPath);
      HostCardSsh.checkLocalSocket(card.controlSocket(machine.sshConfig));
      if (messengerSocket != null) HostCardSsh.checkMessengerSocket(messengerSocket!);
      await _endOrphanedMaster(card);
      if (generation != _generation) return;
      if (chooseMatrix) {
        if (!await _holdPorts(card, generation)) return;
      } else {
        if (matrixHere == card.webPort || matrixHere == card.gitPort) throw PortInUse(machine, matrixHere!);
        await _holdPortsAt(card, generation);
      }
      for (final endpoint in _cardEndpoints(card)) {
        // A leftover nobody holds goes; anything else stays and is said.
        if (FileSystemEntity.typeSync(endpoint, followLinks: false) != FileSystemEntityType.notFound) {
          await removeLeftover(endpoint, connect: _connect);
        }
        if (generation != _generation) return;
        if (FileSystemEntity.typeSync(endpoint, followLinks: false) != FileSystemEntityType.notFound) {
          state = TunnelState.down;
          problem = 'Machine ${card.name} cannot connect: an endpoint already exists and was left alone.';
          return;
        }
      }
      final available = await (keyAvailable?.call(card) ?? _agentHasKey(card));
      if (generation != _generation) return;
      if (!available) {
        state = TunnelState.waitingForKey;
        problem = 'Waiting for your key. Unlock KeePassXC with your selected key available.';
        return;
      }
      await card.publish(machine.sshConfig, writer: writer, environment: configEnvironment, windows: false);
      if (generation != _generation) return;
      // Only where nobody else can put a file is what is found there later told apart; anywhere else nothing is launched.
      for (final endpoint in _cardEndpoints(card)) {
        if (Platform.isWindows ? null : whyNotInOwnDirectory(endpoint) case final why?) {
          state = TunnelState.down;
          problem = 'Machine ${card.name} cannot connect: $why.';
          return;
        }
      }
      final process = await _launch(command);
      if (generation != _generation) {
        await stopOwnedProcess(process);
        return;
      }
      _process = process;
      _mastersHere[card.controlSocket(machine.sshConfig)] = this;
      process.exitCode.then((_) {
        if (identical(_mastersHere[card.controlSocket(machine.sshConfig)], this) &&
            (_process == null || identical(_process, process))) {
          _mastersHere.remove(card.controlSocket(machine.sshConfig));
        }
      }).ignore();
      raised++;
      unawaited(process.stdout.drain<void>());
      final saying = process.stderr.transform(utf8.decoder).transform(const LineSplitter()).toList();
      unawaited(process.exitCode.then((code) => _itEnded(code, saying, generation)));
      final by = DateTime.now().add(_untilItBinds);
      while (generation == _generation && state == TunnelState.raising && DateTime.now().isBefore(by)) {
        final check = await _tighten([openSsh('ssh'), '-F', machine.sshConfig, '-O', 'check', card.name])
            .timeout(_untilExplained);
        if (generation != _generation || state != TunnelState.raising) return;
        if (check.exitCode == 0) {
          // Its endpoints, as bound by this master, once it answers: only these are ever removed by this tunnel.
          for (final endpoint in _cardEndpoints(card)) {
            if (FileSystemEntity.typeSync(endpoint, followLinks: false) != FileSystemEntityType.unixDomainSock) {
              continue;
            }
            if (madeBy(process.pid, endpoint) case final made?) _ownEndpoints[endpoint] = made;
          }
          if (Platform.isMacOS && _ownEndpoints.length < _cardEndpoints(card).length) {
            state = TunnelState.down;
            problem = 'Machine ${card.name} cannot connect: its sockets here were not seen made by its connection.';
            return;
          }
          problem = null;
          state = TunnelState.up;
          await unlockVault();
          return;
        }
        await Future<void>.delayed(pollEvery(const Duration(milliseconds: 50)));
      }
      if (generation != _generation || state == TunnelState.down) return;
      await _stopWhatWeStarted();
      _clearOwnedCardEndpoints();
      state = TunnelState.down;
      problem = 'The SSH connection did not answer within ${_untilItBinds.inSeconds} seconds.';
    } on TimeoutException {
      if (generation != _generation) return;
      state = TunnelState.down;
      problem = 'Checking the machine connection timed out.';
    } on ForwardRefused catch (refused) {
      if (generation != _generation) return;
      _matrixBindRefused = refused is PortInUse;
      state = TunnelState.down;
      problem = refused.words;
    } on HostFilesRefused catch (refused) {
      if (generation != _generation) return;
      state = TunnelState.down;
      problem = refused.message;
      _filesInTheWay = refused.inTheWay;
    } on ProcessException {
      if (generation != _generation) return;
      state = TunnelState.down;
      problem = 'The command needed to connect to this machine is unavailable.';
    } on FileSystemException {
      if (generation != _generation) return;
      state = TunnelState.down;
      problem = 'The files needed to connect to this machine could not be prepared or cleaned up.';
    } finally {
      if (generation == _generation && state == TunnelState.down) {
        await _stopWhatWeStarted();
        _clearOwnedCardEndpoints();
      }
    }
  }

  /// The card's endpoints its master makes here: the daemon's, the control socket and, where the window relays the
  /// card's ports, the socket of each.
  List<String> _cardEndpoints(HostCardSsh card) => [
    machine.socketPath,
    card.controlSocket(machine.sshConfig),
    if (PersonOnlyRelay.here)
      for (final (port, _) in card.forwardsAt(matrixHere: matrixHere)) card.relaySocket(machine.sshConfig, port),
  ];

  /// Holds fixed forge ports and the saved or free Matrix port with the same chooser as plain SSH homeservers.
  Future<bool> _holdPorts(HostCardSsh card, int generation) async {
    if (_relay != null || _carrier != null) {
      // Held from an earlier raise, which a newer one may have overtaken before it saved its port: saved here, so the
      // address handed to Element and the one held never part.
      final saved = _settings.homeservers.where((each) => each.machine == machine.name).firstOrNull?.here;
      if (card.matrixPort case final port? when _matrixHere != null && saved != _matrixHere) {
        await _settings.homeserverPorts.keep(machine, port, _matrixHere!);
      }
      return generation == _generation;
    }
    if (card.matrixPort == null) {
      await _holdPortsAt(card, generation);
      return generation == _generation;
    }
    await _settings.homeserverPorts.hold<void>(
      machine,
      card.matrixPort!,
      (here) async {
        _matrixHere = here;
        if (here == card.webPort || here == card.gitPort) throw PortInUse(machine, here);
        await _holdPortsAt(card, generation);
      },
      // Only while this raise is the current one, whose port could not be saved: a drop let go of the ports itself, and
      // a newer raise goes on with the ones held here.
      release: (_) async {
        if (generation == _generation) await _releaseCardPorts();
      },
      wanted: () => generation == _generation && _wanted,
      freePort: freeMatrixPort,
    );
    return generation == _generation;
  }

  Future<void> _releaseCardPorts() async {
    final relay = _relay;
    _relay = null;
    await relay?.close();
    final carrier = _carrier;
    _carrier = null;
    await carrier?.release();
  }

  Future<void> _holdPortsAt(HostCardSsh card, int generation) async {
    if (desk.isWindows) {
      late final LoopbackCarrier carrier;
      carrier = LoopbackCarrier(
        rolesOf(card, matrixHere: matrixHere),
        carry: (role, abandoned) =>
            _logins.start((marker) => carryCommand(machine, role, marker: marker), abandoned: abandoned),
        budget: _budget,
        bind: bindLoopback,
        onExit: _carriedExited,
        onLost: (port, address) => _carrierLost(carrier, port, address),
      );
      _carrier = carrier;
      try {
        await carrier.hold();
      } on CarrierRefused catch (refused) {
        if (identical(_carrier, carrier)) _carrier = null;
        if (card.matrixPort != null && refused.port == matrixHere) throw PortInUse(machine, refused.port);
        throw HostFilesRefused('Machine ${card.name} cannot connect: ${refused.message}');
      }
      return;
    }
    try {
      await (portsAvailable?.call(card) ?? card.checkPortsAvailable(matrixHere: matrixHere));
    } on HostPortInUse catch (refused) {
      if (card.matrixPort != null && refused.port == matrixHere) throw PortInUse(machine, refused.port);
      rethrow;
    }
    if (generation != _generation || !PersonOnlyRelay.here) return;
    late final PersonOnlyRelay relay;
    relay = _relay = PersonOnlyRelay(
      {
        for (final (port, _) in card.forwardsAt(matrixHere: matrixHere))
          port: card.relaySocket(machine.sshConfig, port),
      },
      loopbacks: [InternetAddress.loopbackIPv4, if (HostCardSsh.ipv6Loopback) InternetAddress.loopbackIPv6],
      onLost: (port, address) => _relayLost(relay, port, address),
    );
    // Only the very socket its master was seen to make, while the card is up: anything else is closed at once.
    relay.routeTo = (socket) => state == TunnelState.up ? _ownEndpoints[socket]?.through : null;
    try {
      await relay.hold();
    } on RelayRefused catch (refused) {
      if (identical(_relay, relay)) _relay = null;
      if (card.matrixPort != null && refused.port == matrixHere) throw PortInUse(machine, refused.port);
      throw HostFilesRefused('Machine ${card.name} cannot connect: $refused.');
    }
    if (generation != _generation && !_wanted && identical(_relay, relay)) await _releaseCardPorts();
  }

  /// On Windows, whose OpenSSH holds no master and binds a `-L` port it cannot prove its own, the window holds the
  /// card's ports itself, on both families, from the first raise until [drop], through every reconnect; each
  /// connection goes over an ssh of its own. Up only once the daemon answered through the relay.
  Future<void> _raiseOnWindows(int generation, HostCardSsh card) async {
    if (!await _holdPorts(card, generation)) return;
    final carrier = _carrier!;
    final available = await (keyAvailable?.call(card) ?? _agentHasKey(card));
    if (generation != _generation) return;
    if (!available) {
      state = TunnelState.waitingForKey;
      problem = 'Waiting for your key. Unlock KeePassXC with your selected key available.';
      return;
    }
    await card.publish(machine.sshConfig, writer: writer, environment: configEnvironment, windows: true);
    if (generation != _generation) return;
    // Each login is an ssh of its own here, so the unlock looks at the host key while the daemon is asked; the vault is
    // opened only once both are well.
    final answered = Completer<bool>();
    final unlocking = switch (_unlocker) {
      final WindowsHostUnlocker own => own.unlock(card, machine.sshConfig, once: answered.future),
      _ => null,
    };
    unlocking?.ignore();
    try {
      final refused = await _askTheDaemon(generation);
      if (generation != _generation || state != TunnelState.raising) return;
      if (refused != null) {
        state = TunnelState.down;
        problem = refused.words;
        _turnedAway = refused.turnedAway;
        _anotherHostKey = refused.anotherHostKey;
        if (_turnedAway) onTurnedAway?.call();
        return;
      }
      answered.complete(true);
    } finally {
      if (!answered.isCompleted) answered.complete(false);
    }
    carrier.carrying = true;
    problem = null;
    state = TunnelState.up;
    await unlockVault(unlocking);
  }

  /// The system closed one of [carrier]'s listeners, so its port is anyone's: the card is down, nothing of it is held
  /// any more, and the next raise binds every port anew, refusing where another program took one meanwhile.
  void _carrierLost(LoopbackCarrier carrier, int port, InternetAddress address) {
    if (!identical(_carrier, carrier)) return;
    _carrier = null;
    // A raise under way stops where it is: what it would set is no longer true.
    _generation++;
    state = TunnelState.down;
    problem =
        'Machine ${machine.hostCard!.name} lost hold of its port $port on ${address.address}, so nothing of it is held '
        'any more. Connect again.';
    onChanged?.call();
  }

  /// The system closed one of [relay]'s listeners, so its port is anyone's: as with the carrier, the card is down and
  /// nothing of it is held, its master included, so down is what it is; the next raise binds every port anew and
  /// moves a Matrix port another program took meanwhile.
  void _relayLost(PersonOnlyRelay relay, int port, InternetAddress address) {
    if (!identical(_relay, relay)) return;
    _relay = null;
    final lost = ++_generation;
    state = TunnelState.down;
    problem =
        'Machine ${machine.hostCard!.name} lost hold of its port $port on ${address.address}, so nothing of it '
        'is held any more. Connect again.';
    // The master's exit then belongs to no raise; endpoints a newer raise made are its own.
    unawaited(
      _stopWhatWeStarted().then((_) {
        if (lost == _generation) _clearOwnedCardEndpoints();
      }),
    );
    onChanged?.call();
  }

  /// Says why the host's relay ended a carried connection, by Core's exits of `porelo service connect`: 64, a role the
  /// host's porelo does not know; 69, a service the host serves none of, whose socket refuses, or whose socket it
  /// refused; 70, a connection that failed while carried. Any other end, such as the client leaving, says nothing.
  void _carriedExited(CarriedRole role, int code) {
    final service = switch (role) {
      CarriedRole.forgeWeb => "forge's web interface",
      CarriedRole.forgeGit => "forge's Git service",
      CarriedRole.homeserver => 'homeserver',
    };
    final name = machine.hostCard!.name;
    final said = switch (code) {
      64 =>
        'Machine $name does not offer its $service: the porelo there is older than this window and does not know it.',
      69 =>
        'Machine $name serves no $service, or it does not answer there: it is down or still starting, or the host '
            'refused its socket.',
      70 => "Machine $name's $service broke off a connection while carrying it.",
      _ => null,
    };
    if (said == null || said == serviceProblem) return;
    serviceProblem = said;
    onChanged?.call();
  }

  /// Asks the daemon what it is through the relay's own ssh, the card's config pinning its host key and key: null once
  /// it answered as a Porelo daemon this window speaks to, else why not. Nothing ssh says on its own is believed.
  Future<({String words, bool turnedAway, bool anotherHostKey})?> _askTheDaemon(int generation) async {
    List<String>? relay(String marker) =>
        machine.relayOn(windows: desk.isWindows, environment: desk.environment, marker: marker)?.command;
    if (relay('') == null) {
      return (
        words: 'This computer has no way to reach the machine\'s daemon.',
        turnedAway: false,
        anotherHostKey: false,
      );
    }
    // The probe's ssh uses the person's key like a carried connection's, so it counts under the same cap of all.
    if (!_budget.take()) {
      return (
        words:
            'This computer already holds as many connections to machines as it allows; Connect again once some '
            'have ended.',
        turnedAway: false,
        anotherHostKey: false,
      );
    }
    final Process process;
    final asking = _asking = Completer<void>();
    try {
      process = await _logins.start((marker) => relay(marker)!, abandoned: asking.future);
    } on Object {
      _budget.giveBack();
      if (generation != _generation) return null;
      rethrow;
    } finally {
      if (identical(_asking, asking)) _asking = null;
    }
    // Its place is free only once it exited.
    unawaited(process.exitCode.then<void>((_) => _budget.giveBack(), onError: (Object _) => _budget.giveBack()));
    if (generation != _generation) {
      await stopOwnedProcess(process);
      return null;
    }
    _process = process;
    raised++;
    final said = <int>[];
    // Bounded, as a relay may print without end.
    final saying = process.stderr.forEach((bytes) {
      said.addAll(bytes);
      if (said.length > 8192) said.removeRange(0, said.length - 8192);
    });
    // A relay gone before it was asked fails here, unawaited otherwise.
    unawaited(process.stdin.done.then<void>((_) {}, onError: (Object _) {}));
    try {
      // The process is stopped below, whatever came of it.
      final connection = DaemonConnection.over(
        incoming: process.stdout,
        outgoing: process.stdin,
        destroy: () {},
        atMost: 64 * 1024,
      );
      bool porelo;
      try {
        final info = await askInfo(connection, within: _untilItBinds, machine: machine.name);
        porelo = isPorelo(info.contracts.map((each) => each.contract));
      } on ContractError {
        porelo = false;
      } on BrokenAnswer {
        porelo = false;
      }
      if (porelo) return null;
      return (
        words: 'Machine ${machine.hostCard!.name} answered, but not as a Porelo daemon this window speaks to.',
        turnedAway: false,
        anotherHostKey: false,
      );
    } on Object {
      if (generation != _generation) return null;
      final code = await process.exitCode.timeout(const Duration(seconds: 1), onTimeout: () => -1);
      await saying.timeout(const Duration(seconds: 1), onTimeout: () {}).catchError((Object _) {});
      final lines = const LineSplitter().convert(utf8.decode(said, allowMalformed: true));
      final words = lines.join(' ');
      return (
        words: code == -1 && lines.isEmpty
            ? 'The machine\'s daemon did not answer within ${_untilItBinds.inSeconds} seconds.'
            : cardStopped(lines, code),
        turnedAway: words.contains('Permission denied'),
        anotherHostKey: saysAnotherHostKey(words),
      );
    } finally {
      if (identical(_process, process)) await _stopWhatWeStarted();
    }
  }

  /// Ends a master of this card an earlier run of this window left, such as before a restart, and the endpoints it left.
  /// Any other at its place is left alone, as one of another login's, as is one a tunnel here runs.
  Future<void> _endOrphanedMaster(HostCardSsh card) async {
    final control = card.controlSocket(machine.sshConfig);
    if (FileSystemEntity.typeSync(control, followLinks: false) != FileSystemEntityType.unixDomainSock) return;
    if (_mastersHere.containsKey(control) || !_leftByUs(control)) return;
    await withEmptySshConfig(
      prefix: 'porelo-control-',
      (config) =>
          _tighten([openSsh('ssh'), '-F', config.path, '-o', 'ControlPath=$control', '-O', 'exit', card.name])
              .timeout(_untilExplained),
    );
    // The master ends after it answered; its endpoints stop answering within a moment.
    for (var wait = 0; wait < 20 && await probeSocket(control, connectToSocket) != SocketProbe.nobody; wait++) {
      await Future<void>.delayed(pollEvery(const Duration(milliseconds: 100)));
    }
    for (final endpoint in _cardEndpoints(card)) {
      await removeLeftover(endpoint);
    }
  }

  /// Retries Core unlock on the existing master without changing fixed endpoints, or waits for the one [begun].
  Future<void> unlockVault([Future<HostUnlockResult>? begun]) async {
    if (machine.hostCard == null || state != TunnelState.up) return;
    final generation = _generation;
    final unlocked = await (begun ?? _unlocker.unlock(machine.hostCard!, machine.sshConfig));
    if (generation != _generation || state != TunnelState.up) return;
    vaultState = unlocked.state;
    vaultProblem = switch (unlocked.state) {
      HostUnlockState.unlocked => null,
      HostUnlockState.waitingForKey => 'Waiting for your key. Unlock KeePassXC to open the machine vault.',
      _ => unlocked.words ?? 'Core could not unlock the machine vault.',
    };
  }

  Future<void> _cancelRaise() async {
    _generation++;
    _wanted = false;
    state = TunnelState.down;
    _carrier?.stopCarrying();
    if (machine.hostCard != null) await _unlocker.cancel(machine.hostCard!.name);
  }

  Future<bool> _agentHasKey(HostCardSsh card) async {
    final result = await _tighten([openSsh('ssh-add'), '-L']).timeout(_untilExplained);
    if (result.exitCode != 0) return false;
    return '${result.stdout}'.split('\n').any((line) => line.split(' ').take(2).join(' ') == card.publicKey);
  }

  /// Removes the card's or the Lima VM's endpoints its master made, each only while it is still that socket.
  void _clearOwnedCardEndpoints() {
    for (final MapEntry(key: endpoint, value: made) in _ownEndpoints.entries) {
      removeSocketIfStill(endpoint, made);
      made.release();
    }
    _ownEndpoints.clear();
  }

  /// Removes the socket this tunnel's ssh made at the socket path, only while it is still that socket.
  void _removeWhatWeMade() {
    if (_made case final made?) {
      removeSocketIfStill(machine.socketPath, made);
      made.release();
    }
    _made = null;
  }

  /// Takes it down and removes what it left.
  ///
  /// Safe to call on a tunnel that was never raised, which is what makes closing the window able
  /// to call it on everything without asking which is which.
  Future<void> drop() async {
    _generation++;
    final wasWanted = _wanted;
    _wanted = false;
    if (machine.hostCard != null && wasWanted) await _unlocker.cancel(machine.hostCard!.name);
    await _stopWhatWeStarted();
    final carrier = _carrier;
    _carrier = null;
    await carrier?.release();
    final relay = _relay;
    _relay = null;
    await relay?.close();
    if (!machine.keepsOneConnection) {
      // Only an endpoint this tunnel's ssh made: one refused as somebody else's stays where it is.
      _removeWhatWeMade();
    } else {
      _clearOwnedCardEndpoints();
      if (machine.isLima) _forgetTheKeyFile();
    }
    state = TunnelState.idle;
  }

  void _forgetTheKeyFile() {
    try {
      final file = File(machine.limaKnownHosts);
      if (_limaConfig != null && file.existsSync()) file.deleteSync();
    } on FileSystemException {
      // It names a public key alone, and the next raise writes it anew.
    }
  }

  /// Takes down the process this tunnel started, if it is still there.
  Future<void> _stopWhatWeStarted() async {
    final process = _process;
    _process = null;
    _mastersHere.removeWhere((_, tunnel) => identical(tunnel, this));
    if (process == null) return;
    await stopOwnedProcess(process);
  }

  // The masters of cards and Lima VMs a tunnel of this program started and still runs, by control socket: a master on a
  // control socket not among them was left by an earlier run of this interface, or is another instance's.
  static final Map<String, Tunnel> _mastersHere = {};

  /// The pid of the master a tunnel of this window started for the card or the Lima VM whose control socket is
  /// [control], while it runs; null where none does.
  static int? masterOf(String control) => _mastersHere[control]?._process?.pid;

  /// Forgets every master of this run, as one that ended without asking leaves them.
  @visibleForTesting
  static void forgetMastersForTest() => _mastersHere.clear();

  /// How long a forward left behind is given to stop answering once it was asked to end.
  static Duration get leftoverEnds => machineWait(const Duration(seconds: 2));

  static Duration _leftOf(Stopwatch waited, Duration most) {
    final left = leftoverEnds - waited.elapsed;
    if (left <= Duration.zero) return const Duration(milliseconds: 1);
    return left < most ? left : most;
  }

  /// What is worth saying about it, or null when there is nothing.
  String? get words => switch (state) {
    TunnelState.raising => problem ?? 'Connecting…',
    TunnelState.down => problem,
    TunnelState.waitingForKey => problem,
    // Up, and the host vault not opened from here: why is said, since every project on it waits.
    TunnelState.up => vaultProblem ?? serviceProblem,
    _ => null,
  };

  Future<void> _itEnded(int code, Future<List<String>> saying, int generation) async {
    // Everything ssh printed, in order. It says one useful sentence and several unhelpful ones,
    // and which is which depends on the failure — so all of it is kept and shown.
    final said = await saying;
    if (!_wanted || generation != _generation) return;
    final words = said.join(' ');
    if (machine.hostCard != null &&
        !desk.isWindows &&
        !PersonOnlyRelay.here &&
        state == TunnelState.raising &&
        machine.hostCard!.matrixPort != null &&
        (words.contains('bind [127.0.0.1]:$matrixHere:') ||
            words.contains('bind [::1]:$matrixHere:') ||
            words.contains('cannot listen to port: $matrixHere')) &&
        words.contains('Address already in use')) {
      _matrixBindRefused = true;
    }
    state = TunnelState.down;
    if (machine.hostCard != null) {
      problem = cardStopped(said, code);
      _turnedAway = words.contains('Permission denied');
      _anotherHostKey = saysAnotherHostKey(words);
      if (_turnedAway) onTurnedAway?.call();
      await _unlocker.cancel(machine.hostCard!.name);
      if (!_wanted || generation != _generation) return;
      onChanged?.call();
      return;
    }
    if (machine.isLima) {
      final another = words.contains('Host key verification failed');
      _notNow = another
          ? NotNow(
              '${machine.vm} answers with another host key than the one kept for it, so this window sent it nothing. '
              'That is usual when you made the VM anew.',
              anotherKey: true,
            )
          : machine.account.isNotEmpty && words.contains('Permission denied')
          ? NotNow(
              '${machine.vm} does not let this window sign in as ${machine.account}. That account may be gone, or its '
              'keys were changed.',
              otherAccount: true,
            )
          : null;
      problem = _notNow?.message ?? (said.isEmpty ? 'The connection to ${machine.vm} ended (exit $code).' : said.last);
      onChanged?.call();
      return;
    }
    problem = said.isEmpty ? 'The SSH connection stopped (exit $code).' : words;
    onChanged?.call();
    if (said.isEmpty) return;
    try {
      final explained = await explainSshRefusal(
        words,
        machine.host,
        _tighten,
        options: machine.loginSshOptions,
      ).timeout(_untilExplained);
      // An older refusal must not replace the result of a newer raise.
      if (!_wanted || generation != _generation || explained == null) return;
      problem = explained;
      onChanged?.call();
    } on TimeoutException {
      // The transport already said why it stopped; a stalled explanation adds nothing.
    }
  }

  /// Makes the endpoint owner-only and says whether it now is.
  ///
  /// `ssh` already creates it that way — it binds under a `0177` umask — so the `chmod` is belt
  /// and braces. **What is returned is the state of the socket, not the exit code of the
  /// command.** A `chmod` that failed on a socket ssh had already made private is nothing to
  /// report, and a `chmod` that succeeded on one that is still group-readable would be a claim
  /// contradicted by the thing itself.
  Future<bool> _ownerOnly() async {
    try {
      await _tighten(<String>['chmod', '600', machine.socketPath]);
    } on ProcessException {
      // Judged below, by looking at the socket.
    }
    return !machine.readableByOthers;
  }

  static Future<Process> _runIt(List<String> command) => Process.start(command.first, command.sublist(1));

  static Future<ProcessResult> _runAndWait(List<String> command) => Process.run(command.first, command.sublist(1));
}

/// Every forward this interface owns.
///
/// **It owns only what it raised.** A machine described by a socket path somebody else forwarded
/// is opened exactly as it always was: nothing is raised, nothing is supervised, and nothing is
/// taken down. That path has no credential handling in it at all, which is why it must keep
/// working untouched.
class Tunnels extends ChangeNotifier {
  /// Constructor taking how to start a forward, injectable for tests.
  Tunnels({
    Settings? settings,
    this.freeMatrixPort,
    Future<Process> Function(List<String> command)? start,
    Future<ProcessResult> Function(List<String> command)? run,
    Duration appears = const Duration(seconds: 10),
    this.keyAvailable,
    this.portsAvailable,
    HostUnlocker? unlocker,
    this.messengerSocket,
    this.writer,
    this.configEnvironment,
    CarrierBudget? carrierBudget,
    this.carrierBind,
    Lima? lima,
    this._processes,
  }) : lima = lima ?? Lima(),
       _settings = settings ?? Settings(MemorySettingsStore()),
       _ownsSettings = settings == null,
       _budget = carrierBudget ?? CarrierBudget(),
       _launch = start,
       _run = run ?? _runIt,
       _untilItBinds = appears,
       _unlocker = unlocker ?? hostUnlockerHere(environment: configEnvironment);

  final Settings _settings;
  final bool _ownsSettings;

  /// The Lima VMs of this Mac.
  final Lima lima;
  final ProcessTable? _processes;

  /// Selects a free Matrix endpoint with the shared bounded chooser; injectable for tests.
  final Future<int> Function()? freeMatrixPort;

  /// The public-key availability boundary, without guessing from remote refusals.
  final Future<bool> Function(HostCardSsh)? keyAvailable;

  /// The fixed-port availability boundary.
  final Future<void> Function(HostCardSsh)? portsAvailable;

  /// The local messenger return endpoint, if needed.
  final String? messengerSocket;

  /// What every card's carried connections may spend together, on Windows.
  final CarrierBudget _budget;

  /// How a carrier binds a card's port on Windows, injectable for tests; null for the exclusive bind.
  final BindLoopback? carrierBind;

  /// The private public-file publisher.
  final HostFileWriter? writer;

  /// The platform config environment, injectable for isolated tests.
  final Map<String, String>? configEnvironment;
  final HostUnlocker _unlocker;
  final Map<String, HostCardSsh> _cards = {};
  final Map<String, Machine> _cardOwners = {};
  final _serial = _TunnelSteps();
  final Set<_TunnelRequest> _requests = {};
  final Map<Machine, int> _trials = {};
  final Map<Machine, Completer<void>> _trialsDone = {};
  final Set<Machine> _retained = {};
  bool _closing = false;

  static Machine _key(Machine machine) => machine;

  static Object _queueKey(Machine machine) => machine.hostCard?.name ?? machine;

  /// Validates a complete imported set without reserving any of its ports.
  void checkCards(Iterable<Machine> machines) {
    final cards = <HostCardSsh>[];
    for (final machine in machines) {
      final card = machine.hostCard;
      if (card == null) continue;
      card.checkAgainst(cards);
      cards.add(card);
    }
  }

  /// Replaces reservations after the previous watched tunnels have been dropped.
  ///
  /// Completes synchronously when the affected queues are idle; otherwise waits
  /// for their preceding work, then reads [machines]. Registered owners keep
  /// their reservations until an explicit drop, including before their first raise.
  /// Hosts added while waiting also wait for their preceding queue steps.
  FutureOr<void> replaceCards(Iterable<Machine> machines) {
    final affected = {..._serial.keys, ...machines.map(_queueKey)};
    final replaced = _serial.run<bool>(affected, () {
      final replacing = machines.toList();
      if (!affected.containsAll(replacing.map(_queueKey))) return false;
      checkCards(replacing);
      for (final machine in replacing) {
        final card = machine.hostCard;
        if (card == null) continue;
        if (_cardOwners[card.name] != null && _cardOwners[card.name] != machine) {
          throw HostFilesRefused('Machine ${card.name} already has a different managed endpoint.');
        }
      }
      _registerCards(replacing);
      return true;
    });
    // Release this step before acquiring new queues to avoid cyclic waits.
    if (replaced is Future<bool>) {
      return replaced.then<void>((done) {
        if (!done) return replaceCards(machines);
      });
    }
    if (!replaced) return replaceCards(machines);
  }

  /// Reserves every imported card's ports before any asynchronous publication.
  ///
  /// Completes synchronously when its host queues are idle; otherwise waits for
  /// their preceding work. Validation failures leave existing reservations intact.
  FutureOr<void> registerCards(Iterable<Machine> machines) {
    final registering = machines.toList();
    return _serial.run<void>(registering.map(_queueKey), () => _registerCards(registering));
  }

  void _registerCards(Iterable<Machine> machines) {
    final candidates = <String, HostCardSsh>{..._cards};
    for (final machine in machines) {
      final card = machine.hostCard;
      if (card == null) continue;
      card.checkAgainst(candidates.values);
      candidates[card.name] = card;
    }
    _cards.addAll(candidates);
    for (final machine in machines) {
      final card = machine.hostCard;
      if (card != null) _cardOwners.putIfAbsent(card.name, () => machine);
    }
  }

  final Future<Process> Function(List<String> command)? _launch;
  final Future<ProcessResult> Function(List<String> command) _run;

  static Future<ProcessResult> _runIt(List<String> command) => Process.run(command.first, command.sublist(1));

  /// How long a forward is given to bind before it is called down.
  final Duration _untilItBinds;
  final Map<Machine, Tunnel> _mine = <Machine, Tunnel>{};

  /// The forward for one machine, or null when this interface did not raise it.
  Tunnel? of(Machine machine) => _mine[_key(machine)];

  /// Whether this interface raised the way in to [machine].
  bool manages(Machine machine) => _mine.containsKey(_key(machine));

  /// Raises the forward for [machine], if it is one this interface manages.
  ///
  /// A machine that names no host is left alone and answers true: it is already reachable, by
  /// somebody else's forward, and there is nothing to do.
  ///
  /// One the window asks for [onItsOwn] is not tried where the server answered with another host key, also when that
  /// is found while the request waits its turn: only the person has it tried again.
  Future<bool> raiseFor(Machine machine, {bool onItsOwn = false}) {
    final request = _TunnelRequest(machine, onItsOwn: onItsOwn);
    _requests.add(request);
    return Future<bool>.sync(
      () => _serial.run<bool>([_queueKey(machine)], () async {
        try {
          if (_closing || request.canceled) return false;
          request.started = true;
          _retained.add(_key(machine));
          return await _raiseShared(machine, request);
        } finally {
          _requests.remove(request);
        }
      }),
    );
  }

  /// Holds a card master for a probe, releasing it only after its last consumer.
  HostTunnelTrial holdForTrial(Machine machine) {
    if (machine.hostCard == null) throw ArgumentError('A shared trial needs a machine card.');
    final request = _TunnelRequest(machine, trial: true);
    _requests.add(request);
    final ready = Future<bool>.sync(
      () => _serial.run<bool>([_queueKey(machine)], () async {
        if (_closing || request.canceled) return false;
        request.started = true;
        _trials.update(_key(machine), (count) => count + 1, ifAbsent: () => 1);
        try {
          return await _raiseShared(machine, request);
        } finally {
          request.interrupt = null;
        }
      }),
    );
    return HostTunnelTrial._(ready, () {
      request.canceled = true;
      return Future<void>.sync(
        () => _serial.run<void>([_queueKey(machine)], () async {
          _requests.remove(request);
          if (request.started) {
            await _releaseTrial(machine);
          } else if (!_trials.containsKey(_key(machine)) &&
              !_retained.contains(_key(machine)) &&
              _mine.containsKey(_key(machine))) {
            await _finishDrop(machine);
          }
        }),
      );
    });
  }

  Future<void> _releaseTrial(Machine machine) async {
    final key = _key(machine);
    final count = _trials[key];
    if (count == null) return;
    if (count > 1) {
      _trials[key] = count - 1;
      return;
    }
    _trials.remove(key);
    final done = _trialsDone.remove(key);
    try {
      if (!_retained.contains(key)) await _finishDrop(machine);
    } finally {
      done?.complete();
    }
  }

  Future<bool> _raiseShared(Machine machine, _TunnelRequest request) async {
    if (_closing) return false;
    try {
      final card = machine.hostCard;
      if (card != null && _cardOwners[card.name] != null && _cardOwners[card.name] != machine) {
        throw HostFilesRefused('Machine ${card.name} already has a different managed endpoint.');
      }
      _registerCards([machine]);
      if (card != null) _cardOwners[card.name] = machine;
    } on HostFilesRefused catch (refused) {
      final tunnel = _mine.putIfAbsent(_key(machine), () => _newTunnel(machine));
      tunnel.state = TunnelState.down;
      tunnel.problem = refused.message;
      return false;
    }
    return _raiseFor(machine, request);
  }

  Future<bool> _raiseFor(Machine machine, _TunnelRequest request) async {
    // A machine this build cannot reach is said so where it is opened, never forwarded.
    if (machine.hostCard != null && machine.whyNotReachableHere != null) return false;
    // A card's relay carries only the daemon; its services, the return path and Core's unlock still need the tunnel.
    if (!machine.needsATunnel ||
        machine.whyNotReachableHere != null ||
        (machine.relay != null && machine.hostCard == null)) {
      return true;
    }
    final tunnel = _mine.putIfAbsent(_key(machine), () => _newTunnel(machine));
    if (request.onItsOwn && tunnel.anotherHostKey) return false;
    request.interrupt = tunnel._cancelRaise;
    if (tunnel.state == TunnelState.up && !request.asksAgain) {
      if (machine.hostCard != null && tunnel.vaultState != HostUnlockState.unlocked) await tunnel.unlockVault();
      return tunnel.state == TunnelState.up;
    }
    await tunnel.raise();
    notifyListeners();
    return tunnel.state == TunnelState.up;
  }

  /// Until when each machine just prepared may still turn the person away: it makes their account only on its first
  /// follow.
  final Map<String, DateTime> _admitting = {};

  /// Waits for [host] to admit the person until [by]: until then, its turning them away is waiting, not a refusal.
  void awaitAdmission(String host, {required DateTime by}) {
    _admitting[host] = by;
    _admissionEnds.remove(host)?.cancel();
    notifyListeners();
  }

  /// [host] turned the person away during its wait: when the wait ends, what it says turns into the refusal by
  /// itself, without another raise to say it, so whoever shows it hears then.
  void _turnedAwayWhileAdmitting(String host) {
    final by = _admitting[host];
    if (by == null || _admissionEnds.containsKey(host)) return;
    final left = by.difference(DateTime.now());
    if (left.isNegative) return;
    _admissionEnds[host] = Timer(left, () {
      _admissionEnds.remove(host);
      notifyListeners();
    });
  }

  final Map<String, Timer> _admissionEnds = {};

  @override
  void dispose() {
    for (final ends in _admissionEnds.values) {
      ends.cancel();
    }
    if (_ownsSettings) _settings.dispose();
    super.dispose();
  }

  /// Whether [host] was prepared so lately that it may not yet have made the person's account.
  bool awaitsAdmission(String host) => _admitting[host]?.isAfter(DateTime.now()) ?? false;

  Tunnel _newTunnel(Machine machine) => Tunnel(
    machine,
    settings: _settings,
    freeMatrixPort: freeMatrixPort,
    start: _launch,
    run: _run,
    appears: _untilItBinds,
    onChanged: notifyListeners,
    keyAvailable: keyAvailable,
    portsAvailable: portsAvailable,
    unlocker: _unlocker,
    messengerSocket: messengerSocket,
    writer: writer,
    budget: _budget,
    bindLoopback: carrierBind,
    configEnvironment: configEnvironment,
    lima: lima,
    processes: _processes,
    awaitsAdmission: () => machine.hostCard != null && awaitsAdmission(machine.hostCard!.name),
    onTurnedAway: () {
      if (machine.hostCard case final card?) _turnedAwayWhileAdmitting(card.name);
    },
  );

  /// Raises a forward for a trial, owned by the caller and never listed here.
  ///
  /// Kept out of [of]: a trial is not a machine being watched, and the caller takes it down.
  Future<Tunnel> trial(Machine machine) async {
    if (machine.hostCard != null) {
      throw const HostFilesRefused('Use the shared machine connection for machines with a card.');
    }
    final tunnel = Tunnel(
      machine,
      start: _launch,
      run: _run,
      appears: _untilItBinds,
      lima: lima,
      processes: _processes,
    );
    await tunnel.raise();
    return tunnel;
  }

  /// Has [work] run commands in the Lima VM of [machine], each as the account it signs in with, over one connection of
  /// their own that ends with it.
  Future<T> overLima<T>(
    Machine machine,
    Future<T> Function(Future<Ran> Function(List<String> command) run) work,
  ) async {
    final tunnel = await trial(machine);
    try {
      if (tunnel.state != TunnelState.up) throw LimaRefused(tunnel.problem ?? '${machine.vm} was not reached.');
      return await work((command) => _ranOver(machine, command));
    } finally {
      await tunnel.drop();
    }
  }

  Future<Ran> _ranOver(Machine machine, List<String> command) async {
    final ended = await _run(onTheMachine(machine, command, terminal: false)!)
        .timeout(machineWait(const Duration(seconds: 30), machine: machine.name));
    return (code: ended.exitCode, out: '${ended.stdout}', err: '${ended.stderr}');
  }

  /// Raises it again after it dropped.
  ///
  /// Without being asked, because a forward that goes away is not a decision anybody made — but
  /// only for one this interface raised, and only while it is still wanted.
  /// Only a machine [raiseFor] holds and no [dropFor] has let go, judged when its own step starts.
  Future<void> raiseAgainIfItDropped(Machine machine) {
    final request = _TunnelRequest(machine);
    _requests.add(request);
    return Future<void>.sync(
      () => _serial.run<void>([_queueKey(machine)], () async {
        try {
          final tunnel = _mine[_key(machine)];
          // A card carried on Windows has no ssh of its own whose end says it dropped: its daemon is asked again.
          final asksAgain = tunnel?._carrier != null && tunnel?.state == TunnelState.up;
          if (_closing ||
              request.canceled ||
              !_retained.contains(_key(machine)) ||
              (tunnel != null &&
                  !asksAgain &&
                  tunnel.state != TunnelState.down &&
                  tunnel.state != TunnelState.waitingForKey)) {
            return;
          }
          request
            ..started = true
            ..asksAgain = asksAgain;
          await _raiseShared(machine, request);
        } finally {
          _requests.remove(request);
        }
      }),
    );
  }

  /// The line that would start a daemon on [machine], shown before anybody agrees and run unchanged after.
  static List<String> startCommandFor(Machine machine) => startCommand(machine);

  /// What is run at the far end to start a daemon, held apart so a scenario can say what was asked of the machine.
  static const String startsIt = startScript;

  /// The line that would stop the daemon on [machine], shown before anybody agrees and run unchanged after.
  static List<String> stopCommandFor(Machine machine) => stopCommand(machine);

  /// What is run at the far end to stop it: the mirror of [startsIt].
  static const String stopsIt = stopScript;

  /// The line that asks a machine which uid its login account has.
  static List<String> loginUidCommandFor(Machine machine) => loginUidCommand(machine);

  /// The same line for a login known only by where it is, before there is a machine to describe.
  static List<String> loginUidCommandAt(String host, {List<String> options = const <String>[]}) =>
      loginUidCommandAtHost(host, options: options);

  /// Stops the daemon on [machine], for somebody who has been asked and said yes.
  ///
  /// **Only for a machine this interface forwards**, for the same reason as a start.
  Future<Started> stopPoreloOn(Machine machine) async {
    final why = machine.whyNotReachableHere;
    if (why != null) return Started(went: false, words: why);
    if (!machine.needsATunnel) {
      return const Started(
        went: false,
        words: 'This machine has no SSH login configured; its connection is managed elsewhere.',
      );
    }
    return _said(stopCommandFor(machine));
  }

  /// Starts a daemon on [machine], over the same transport that forwards it.
  ///
  /// **Only for a machine this interface forwards.** A socket somebody else forwarded names no
  /// host to log into, and running something on a machine described by nothing but a path is not a
  /// thing this can guess at.
  ///
  /// Running a line at the far end is further into somebody else's machine than forwarding a
  /// socket goes, and the caller asks first — which is why this takes no decision of its own.
  Future<Started> startPoreloOn(Machine machine) async {
    final why = machine.whyNotReachableHere;
    if (why != null) return Started(went: false, words: why);
    if (!machine.canBeStartedHere) {
      return const Started(
        went: false,
        words: 'This machine has no SSH login configured; its connection is managed elsewhere.',
      );
    }
    return _said(startCommandFor(machine));
  }

  /// Runs [line] and answers whether it went and what it said.
  Future<Started> _said(List<String> line) async {
    try {
      final result = await _run(line);
      // ssh's own words, whichever stream they came on: the useful sentence is on stderr when the
      // far end refused and on stdout when it did something.
      final said = <String>[
        '${result.stdout}'.trim(),
        '${result.stderr}'.trim(),
      ].where((each) => each.isNotEmpty).join(' ');
      final went = result.exitCode == 0;
      return Started(
        went: went,
        words: said.isNotEmpty
            ? said
            : went
            ? 'It ran and said nothing.'
            : 'ssh gave up, exit code ${result.exitCode}.',
      );
    } on ProcessException catch (ex) {
      return Started(went: false, words: ex.message);
    }
  }

  /// The uid of the account this interface logs in as on [machine], or null when it cannot say.
  ///
  /// **Read-only, and asked without a question**. `id -u`
  /// reports the caller's own uid, needs no privilege and changes nothing, and it is only ever run
  /// as part of a trial somebody asked for. **Every failure is null**: a trial that cannot learn the
  /// uid says what it said before rather than guessing one.
  Future<int?> loginUidOn(Machine machine) async {
    if (!machine.needsATunnel) return null;
    if (machine.isLima) {
      return of(machine)?.limaUid ?? await _loginUidAt(machine.host, options: machine.loginSshOptions);
    }
    if (machine.kind != 'host') return loginUidAt(machine.host);
    return _loginUidAt(machine.host, options: machine.loginSshOptions);
  }

  /// Throws a [NotNow] in words where no Porelo answers in the Lima VM of [machine], whose connection is up: ssh takes
  /// a connection to a socket that is not there and only then closes it, which tells nobody why. [socket] is another
  /// place of the daemon's socket, for a test.
  Future<void> refuseWithoutDaemon(Machine machine, {String? socket}) async {
    final over = of(machine);
    if (over == null || !await daemonIsMissing(machine, over: over, socket: socket)) return;
    PoreloInVm? has;
    try {
      // Asked as the account signed in with, which is not Lima's where a person chose another one.
      has = machine.account.isEmpty
          ? await lima.poreloIn(machine.vm)
          : Lima.poreloSaid(machine.vm, await _ranOver(machine, const ['sh', '-c', Lima.whetherSetUp]));
    } on Exception {
      // Not known, so nothing is said of a setup, which would run over the Porelo that may be there.
    }
    if (machine.account.isNotEmpty && (has == PoreloInVm.none || has == PoreloInVm.installed)) {
      throw NotNow(
        'Porelo is not set up in the account ${machine.account} of ${machine.vm} any more.',
        otherAccount: true,
      );
    }
    throw switch (has) {
      PoreloInVm.none => const NotNow(Lima.notInstalledWords, neverSetUp: true),
      PoreloInVm.installed => const NotNow(Lima.notSetUpWords, neverSetUp: true),
      PoreloInVm.setUp || null => NotNow(Lima.withoutDaemonWords(machine.vm)),
    };
  }

  /// Whether the Lima VM of [machine] said, asked [over] its connection, that its daemon's socket is not there or
  /// refuses. False where it could not be asked: a connection that broke says nothing about the daemon.
  Future<bool> daemonIsMissing(Machine machine, {required Tunnel over, String? socket}) async {
    final uid = over.limaUid;
    return uid != null && !await daemonAnswersIn(machine, socket ?? limaDaemonSocket(uid));
  }

  /// Why the last login [loginUidAt] tried was refused, in words a person can act on; null where it
  /// was not refused or ssh said nothing that tells.
  String? lastLoginRefusal;

  /// The uid of the account [host] logs in as, or null when it cannot say: what the wizard asks
  /// when a person knows only how they log in, and not where Porelo's socket is there.
  Future<int?> loginUidAt(String host) => _loginUidAt(host);

  Future<int?> _loginUidAt(String host, {List<String> options = const <String>[]}) async {
    lastLoginRefusal = null;
    try {
      final result = await _run(loginUidCommandAt(host, options: options));
      if (result.exitCode != 0) {
        lastLoginRefusal = await explainSshRefusal('${result.stderr}', host, _run, options: options);
        return null;
      }
      return int.tryParse('${result.stdout}'.trim());
    } on ProcessException {
      return null;
    }
  }

  /// Re-adds the forge's web forward of [machine]'s card on its live ssh master, leaving the master and every session
  /// over it - terminals, the daemon's link, the other forwards - as they are. Answers why it could not, or null.
  Future<String?> forwardTheForgeAnew(Machine machine) async {
    final card = machine.hostCard;
    final forward = card?.forwards.where((each) => each.$1 == card.webPort).firstOrNull;
    if (card == null || forward == null) return 'This machine has no forge to forward.';
    if (of(machine)?.state != TunnelState.up) return 'The connection to ${card.name} is not up.';
    // On Windows the window holds the forge's port itself and each connection opens its own ssh: nothing to raise anew.
    if (of(machine)?._carrier != null) return null;
    // On Linux the window holds it too, and relays each connection to the master's socket: nothing to raise anew.
    if (of(machine)?._relay != null) return null;
    final spec = [
      for (final listen in HostCardSsh.listenSpecs(forward.$1, forward.$2)) ...['-L', listen],
      card.name,
    ];
    // A forward that is gone already cannot be cancelled, which is no reason not to add it again.
    await _run([openSsh('ssh'), '-F', machine.sshConfig, '-O', 'cancel', ...spec]);
    final added = await _run([openSsh('ssh'), '-F', machine.sshConfig, '-O', 'forward', ...spec]);
    if (added.exitCode == 0) return null;
    // A master raises each listen on its own: one family may be up while another program took the port on the other.
    // Half a forward is none, or a browser trying that other family first hands that program the person's sign-in.
    await _run([openSsh('ssh'), '-F', machine.sshConfig, '-O', 'cancel', ...spec]);
    final said = '${added.stderr}'.trim();
    return said.isEmpty ? 'ssh did not add the forward again.' : said;
  }

  /// Explains ssh's own failure using the configuration of the same login.
  Future<String?> explainRefusal(String said, String host, {List<String> options = const <String>[]}) =>
      explainSshRefusal(said, host, _run, options: options);

  /// Takes down the forward for one machine, if this interface raised it.
  Future<void> dropFor(Machine machine) async {
    for (final request in _requests) {
      if (request.machine == machine && !request.trial && !request.started) request.canceled = true;
    }
    final dropped = await _serial.run<_TrialDrain>([_queueKey(machine)], () async {
      final key = _key(machine);
      _retained.remove(key);
      _settings.homeserverPorts.seen(machine.name);
      if (_trials.containsKey(key)) {
        return _TrialDrain(_trialsDone.putIfAbsent(key, Completer<void>.new).future);
      }
      await _finishDrop(machine);
      return const _TrialDrain(null);
    });
    await dropped.done;
  }

  /// Takes down the forward for one card machine and then, in its host's queue, removes the files published for its
  /// card, unless a raise queued meanwhile took the card again: a raise never loses the files it published.
  Future<void> dropAndUnpublish(Machine machine) async {
    await dropFor(machine);
    final card = machine.hostCard;
    if (card == null) return;
    await _serial.run<void>([_queueKey(machine)], () async {
      if (_cardOwners.containsKey(card.name) || _mine.containsKey(_key(machine))) return;
      await card.unpublish(machine.sshConfig, environment: configEnvironment, windows: desk.isWindows);
    });
  }

  Future<void> _finishDrop(Machine machine) async {
    final tunnel = _mine.remove(_key(machine));
    try {
      if (tunnel != null) {
        await tunnel.drop();
        notifyListeners();
      }
    } finally {
      final card = machine.hostCard;
      if (card != null && _cardOwners[card.name] == machine) {
        _cardOwners.remove(card.name);
        _cards.remove(card.name);
      }
    }
  }

  /// Takes down everything this interface raised.
  ///
  /// Called when the window closes. **Only what is in here** — a forward somebody else raised is
  /// not in this map and is therefore untouchable, which is the whole of that criterion.
  Future<void> dropEverything() async {
    _closing = true;
    // A raise that waits for Lima would hold the end as long as Lima takes.
    await lima.endPending();
    Object? failure;
    StackTrace? trace;
    Future<void> attempt(Future<void> Function() work) async {
      try {
        await work();
      } catch (error, stack) {
        failure ??= error;
        trace ??= stack;
      }
    }

    // Interrupt current I/O without changing ownership ahead of its queued cleanup.
    final interrupting = attempt(
      () async => Future.wait([
        for (final request in _requests)
          if (request.interrupt case final interrupt?) Future<void>.sync(interrupt),
      ]),
    );
    final settling = attempt(() async => Future.wait(_serial.pending));
    await _serial.run<void>(_serial.keys, () async {
      await interrupting;
      await settling;
      // Together, so each gets its end and its SIGKILL within the window's bound however many ignore the end.
      await Future.wait([for (final machine in _mine.keys.toList()) attempt(() => _finishDrop(machine))]);
      _cards.clear();
      _cardOwners.clear();
      _trials.clear();
      for (final waiting in _trialsDone.values) {
        waiting.complete();
      }
      _trialsDone.clear();
      _retained.clear();
      notifyListeners();
    });
    if (failure != null) Error.throwWithStackTrace(failure!, trace!);
  }
}

class _TunnelRequest {
  _TunnelRequest(this.machine, {this.trial = false, this.onItsOwn = false});

  final Machine machine;
  final bool trial;
  final bool onItsOwn;
  bool started = false;
  bool canceled = false;

  /// Whether a tunnel that is up is raised again all the same, to ask its daemon anew.
  bool asksAgain = false;
  Future<void> Function()? interrupt;
}

class _TrialDrain {
  const _TrialDrain(this.done);

  final Future<void>? done;
}

class _TunnelSteps {
  final keys = <Object>{};
  final pending = <Future<dynamic>>{};
  final _tails = <Object, Future<void>>{};

  FutureOr<T> run<T>(Iterable<Object> names, FutureOr<T> Function() work) {
    final affected = names.toSet();
    keys.addAll(affected);
    final preceding = <Future<void>>{for (final key in affected) ?_tails[key]};
    final completed = Completer<void>();
    for (final key in affected) {
      _tails[key] = completed.future;
    }
    void finish() {
      for (final key in affected) {
        if (identical(_tails[key], completed.future)) _tails.remove(key);
      }
      // The caller receives the error; the next step only waits for completion.
      completed.complete();
    }

    FutureOr<T> start() {
      try {
        final result = work();
        if (result is Future<T>) return result.whenComplete(finish);
        finish();
        return result;
      } catch (_) {
        finish();
        rethrow;
      }
    }

    final result = preceding.isEmpty ? start() : Future.wait(preceding).then((_) => start());
    if (result is Future<T>) {
      pending.add(result);
      unawaited(
        result.then<void>(
          (_) => pending.remove(result),
          onError: (Object error, StackTrace stack) {
            pending.remove(result);
          },
        ),
      );
    }
    return result;
  }
}

/// One temporary consumer of a shared host-card master.
class HostTunnelTrial {
  HostTunnelTrial._(this.ready, this._release);

  /// Whether the shared transport reached its host.
  final Future<bool> ready;
  final Future<void> Function() _release;
  Future<void>? _released;

  /// Releases this consumer once, preserving watched masters and other probes.
  Future<void> release() => _released ??= _release();
}
