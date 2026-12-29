import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'login_forward.dart';
import 'machines.dart';
import 'settings.dart';
import 'tunnel.dart';
import '../wire/limit_factors.dart';

/// The homeserver of each machine whose chats a person opened from this computer, **forwarded while the window runs**,
/// since the person's own client keeps its server open: one for each machine, shared by every chat on it.
///
/// Each is kept in [Settings], so the window raises it again when it starts. One that drops is
/// raised again on the next look, and one that cannot be says why where a person looks.
class HomeserverForwards extends ChangeNotifier {
  /// Constructor taking where the homeservers are kept, how a forward is raised, and how a port
  /// is tried.
  HomeserverForwards(
    this._settings, {
    RaiseLoginForward? raise,
    RaiseForwardFrom? raiseFrom,
    Future<int> Function()? freePort,
    Future<bool> Function(int port)? answers,
    this.lookEvery = const Duration(seconds: 30),
    this.tunnels,
  }) : _raise = raise ?? raiseForward,
       _raiseFrom =
           raiseFrom ??
           ((Machine machine, int port, int here) =>
               here == port && raise != null ? raise(machine, port) : raiseForwardFrom(machine, port, here)),
       _freePort = freePort ?? freeLoopbackPort,
       _answers = answers ?? answering {
    _settings.homeserverPorts.addListener(_portChoicesChanged);
  }

  void _portChoicesChanged() {
    if (!_disposed) notifyListeners();
  }

  /// The host tunnel owner, whose own forward reaches the homeserver at the port a host's card names.
  Tunnels? tunnels;

  /// Whether a forwarded port answers here: a connection to it, as a Matrix client makes one. Injectable,
  /// as [raiseLoginForward] is, so the frame is judged without a port.
  static Future<bool> Function(int port) answering = _answersHere;

  final Settings _settings;
  final RaiseLoginForward _raise;
  final RaiseForwardFrom _raiseFrom;
  final Future<int> Function() _freePort;
  final Future<bool> Function(int port) _answers;

  /// How often each held forward is tried, and raised again where it dropped.
  final Duration lookEvery;

  // By machine name, with the machine and port each was raised for: a name may come to mean another machine.
  final Map<String, ({Machine machine, int port, int here, HeldForward forward})> _held = {};
  final Map<String, String> _problems = <String, String>{};
  final Map<String, ({Machine machine, int port, Future<void> done})> _raising = {};
  Timer? _looking;
  Machines? _machines;
  bool _lookingNow = false;
  bool _disposed = false;

  int? _keptFor(Machine machine) =>
      _settings.homeservers.where((each) => each.machine == machine.name).firstOrNull?.port;

  /// The entry of [name] the window keeps a way to; null for one taken off the list or disconnected.
  static Machine? _connected(Machines machines, String name) =>
      machines.all.where((each) => each.name == name && !each.disconnected).firstOrNull;

  bool _takingOff(String name) =>
      _machines?.all.any((each) => each.name == name && _machines!.takingOff(each)) ?? false;

  // By the whole entry: another machine may be listed under the name by now. Before the first [restore] no list is
  // known, and every machine asked for is one.
  bool _isGone(Machine machine) => switch (_machines) {
    final machines? => machine.disconnected || !machines.all.contains(machine),
    null => false,
  };

  bool _holds(Machine machine, int port) => switch (_held[machine.name]) {
    final held? => held.machine == machine && held.port == port && held.forward.live,
    null => false,
  };

  /// The port at which a Matrix client here reaches [machine]'s homeserver, or null where it is not forwarded.
  int? portOf(Machine machine) {
    final port = _keptFor(machine);
    if (port == null) return null;
    if (machine.hostCard case final card?) {
      final tunnel = tunnels?.of(machine);
      final here = _settings.homeservers.where((each) => each.machine == machine.name).firstOrNull?.here;
      return port == card.matrixPort && tunnel?.state == TunnelState.up && tunnel?.matrixHere == here ? here : null;
    }
    return _holds(machine, port) ? _held[machine.name]!.here : null;
  }

  /// Every homeserver that cannot be forwarded now, with why: said under *Needs you*, since a Matrix
  /// client here cannot reach it until it is.
  List<({String machine, String words})> get refused => [
    for (final each in _settings.homeservers)
      if (_problems[each.machine] case final words? when !_takingOff(each.machine))
        (machine: each.machine, words: words),
  ];

  /// Homeservers reached at a new local address after a saved port was taken.
  List<({String machine, String words})> get moved => _settings.homeserverPorts.moved;

  /// Acknowledges the new address, using the same Seen action as other machine notices.
  void movedSeen(String machine) {
    if (!_disposed) _settings.homeserverPorts.seen(machine);
  }

  /// Tries [machine]'s homeserver again, as remembered.
  Future<void> retry(Machine machine) async {
    final port = _keptFor(machine);
    if (port != null) await _raiseFor(machine, port);
  }

  /// Why [machine]'s homeserver is not forwarded, or null.
  String? problemOf(Machine machine) => _problems[machine.name];

  /// Holds [machine]'s homeserver forwarded on [port] from now on, and remembers it. Throws a [ForwardRefused] for
  /// any port but the one a host's card names: the card is what the person took in, not what the host answers.
  Future<void> hold(Machine machine, int port) async {
    if (_disposed || _isGone(machine) || machine.sharesPortsHere || machine.host.isEmpty) return;
    if (machine.hostCard case final card? when card.matrixPort != port) {
      throw ForwardRefused("Port $port is not the Matrix port on ${machine.name}'s card.");
    }
    await _settings.rememberHomeserver(machine.name, port);
    // Taken off the list while it was written: the next machine of this name has a port of its own.
    if (_machines case final machines? when !machines.all.any((each) => each.name == machine.name)) {
      return _settings.forgetHomeserver(machine.name);
    }
    await _raiseFor(machine, port);
  }

  /// Raises again what was held before, for the machines in [machines], and keeps looking.
  Future<void> restore(Machines machines) async {
    if (_disposed) return;
    tunnels = machines.tunnels;
    _machines?.removeListener(_letGo);
    _machines = machines..addListener(_letGo);
    await _lookAtEach(machines);
    if (_disposed) return;
    _looking?.cancel();
    _looking = Timer.periodic(pollEvery(lookEvery), (_) => unawaited(_look(machines)));
  }

  /// One look at a time: a look that outlasts [lookEvery], over slow ssh, is not started again
  /// beside itself.
  Future<void> _look(Machines machines) async {
    if (_lookingNow) return;
    _lookingNow = true;
    try {
      await _lookAtEach(machines);
    } finally {
      _lookingNow = false;
    }
  }

  Future<void> _lookAtEach(Machines machines) async {
    for (final each in _settings.homeservers) {
      if (_disposed) return;
      if (_takingOff(each.machine)) continue;
      if (_connected(machines, each.machine) case final machine?) await _raiseFor(machine, each.port, onItsOwn: true);
    }
  }

  /// Closes the forward of every machine taken off the list, changed or disconnected, and says nothing more of one
  /// that is gone.
  void _letGo() {
    final machines = _machines;
    if (machines == null || _disposed) return;
    final held = [
      for (final MapEntry(:key, :value) in _held.entries)
        if (_isGone(value.machine)) key,
    ];
    final said = {
      ..._problems.keys,
      ...moved.map((each) => each.machine),
    }.where((name) => _connected(machines, name) == null).toList();
    if (held.isEmpty && said.isEmpty) return;
    for (final name in held) {
      unawaited(_held.remove(name)!.forward.close());
      _settings.homeserverPorts.seen(name);
    }
    said.forEach(_problems.remove);
    said.forEach(_settings.homeserverPorts.seen);
    notifyListeners();
  }

  /// Raises [machine]'s forward, **once at a time**: a second ask while one is being raised waits for that one rather
  /// than raising a second on the same port.
  Future<void> _raiseFor(Machine machine, int port, {bool onItsOwn = false}) {
    final underway = _raising[machine.name];
    if (underway != null) {
      return underway.machine == machine && underway.port == port
          ? underway.done
          : underway.done.then((_) => _raiseFor(machine, port, onItsOwn: onItsOwn));
    }
    // A block, not an arrow: `remove` answers the very future being completed, which whenComplete
    // would wait for, and so never complete.
    final raising = _raiseOnce(machine, port, onItsOwn: onItsOwn).whenComplete(() {
      _raising.remove(machine.name);
    });
    _raising[machine.name] = (machine: machine, port: port, done: raising);
    return raising;
  }

  Future<void> _raiseOnce(Machine machine, int port, {required bool onItsOwn}) async {
    final key = machine.name;
    if (_disposed || _isGone(machine) || machine.sharesPortsHere || machine.host.isEmpty) return;
    if (machine.hostCard case final card?) {
      await _held.remove(key)?.forward.close();
      final owner = tunnels;
      if (port != card.matrixPort) return _say(machine, 'The remembered Matrix port differs from this machine card.');
      if (owner == null) return _say(machine, 'The shared machine connection is unavailable.');
      final up = await owner.raiseFor(machine, onItsOwn: onItsOwn);
      if (_disposed || _isGone(machine)) return;
      final here = owner.of(machine)?.matrixHere;
      if (up && here != null) {
        try {
          await _settings.homeserverPorts.keep(machine, port, here);
        } on ForwardRefused catch (refused) {
          return _say(machine, refused.words);
        } on Object catch (error) {
          return _say(machine, 'The homeserver local address could not be saved: $error');
        }
      }
      return _say(
        machine,
        up && here != null ? null : owner.of(machine)?.problem ?? 'The machine connection could not be reached.',
      );
    }
    if (_holds(machine, port) && await _answers(_held[key]!.here) && _holds(machine, port)) return;
    await _held.remove(key)?.forward.close();
    try {
      final (raised, here) = await _raiseHere(machine, port);
      // Closed meanwhile, or the machine let go: nobody would ever take this one down.
      if (_disposed || _isGone(machine)) {
        await raised.close();
        return;
      }
      _held[key] = (machine: machine, port: port, here: here, forward: raised);
      _say(machine, null);
    } on ForwardRefused catch (refused) {
      await _held.remove(key)?.forward.close();
      _say(machine, refused.words);
    } on Object catch (error) {
      await _held.remove(key)?.forward.close();
      _say(machine, 'The homeserver could not be forwarded: $error');
    }
  }

  Future<(HeldForward, int)> _raiseHere(Machine machine, int port) {
    final before = _settings.homeservers.where((each) => each.machine == machine.name).firstOrNull?.here;
    return _settings.homeserverPorts.hold<HeldForward>(
      machine,
      port,
      (here) => before == null && here == port ? _raise(machine, port) : _raiseFrom(machine, port, here),
      release: (held) => held.close(),
      wanted: () => !_disposed && !_isGone(machine),
      freePort: _freePort,
    );
  }

  /// Keeps [words] as why [machine]'s homeserver is not forwarded, null where it is; nothing of a machine let go.
  void _say(Machine machine, String? words) {
    if (_disposed || _isGone(machine) || machine.sharesPortsHere || machine.host.isEmpty) return;
    if (words == null) {
      _problems.remove(machine.name);
    } else {
      _problems[machine.name] = words;
    }
    notifyListeners();
  }

  static Future<bool> _answersHere(int port) async {
    try {
      final socket = await Socket.connect(
        InternetAddress.loopbackIPv4,
        port,
        timeout: serviceWait(const Duration(seconds: 2)),
      );
      socket.destroy();
      return true;
      // A far end that resets the connection while it is made is an OSError, not a SocketException.
    } on SocketException {
      return false;
    } on OSError {
      return false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _settings.homeserverPorts.removeListener(_portChoicesChanged);
    _looking?.cancel();
    _machines?.removeListener(_letGo);
    for (final each in _held.values) {
      unawaited(each.forward.close());
    }
    _held.clear();
    super.dispose();
  }
}
