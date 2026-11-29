import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'login_forward.dart';
import 'machines.dart';
import 'settings.dart';
import 'tunnel.dart';
import '../wire/limit_factors.dart';

/// The homeservers a person joined from this computer, **forwarded while the window runs**, not
/// only while the Messages dialog is open (walk 10: nheko lost its server the moment
/// the dialog closed, and two messages went nowhere).
///
/// Each is kept in [Settings], so the window raises it again when it starts. One that drops is
/// raised again on the next look, and one that cannot be says why where a person looks.
class HomeserverForwards extends ChangeNotifier {
  /// Constructor taking where joined homeservers are kept, how a forward is raised, and how a port
  /// is tried.
  HomeserverForwards(
    this._settings, {
    RaiseLoginForward? raise,
    Future<bool> Function(int port)? answers,
    this.lookEvery = const Duration(seconds: 30),
    this.tunnels,
  }) : _raise = raise ?? raiseForward,
       _answers = answers ?? answering;

  /// The host tunnel owner, shared by all Matrix projects on an imported host.
  Tunnels? tunnels;

  /// Whether a forwarded port answers here: a connection to it, as a Matrix client makes one. Injectable,
  /// as [raiseLoginForward] is, so the frame is judged without a port.
  static Future<bool> Function(int port) answering = _answersHere;

  final Settings _settings;
  final RaiseLoginForward _raise;
  final Future<bool> Function(int port) _answers;

  /// How often each held forward is tried, and raised again where it dropped.
  final Duration lookEvery;

  final Map<String, HeldForward> _held = <String, HeldForward>{};
  final Map<String, String> _problems = <String, String>{};
  final Map<String, Future<void>> _raising = <String, Future<void>>{};
  Timer? _looking;
  bool _lookingNow = false;
  bool _disposed = false;

  static String _key(String machine, String project) => '$machine/$project';

  /// The port at which a Matrix client here reaches [project]'s homeserver on [machine], or null
  /// where it is not forwarded.
  int? portOf(Machine machine, String project) {
    if (machine.hostCard case final card?) {
      return tunnels?.of(machine)?.state == TunnelState.up ? card.matrixPort : null;
    }
    final key = _key(machine.name, project);
    if (!_held.containsKey(key)) return null;
    return _settings.homeservers
        .where((each) => each.machine == machine.name && each.project == project)
        .firstOrNull
        ?.port;
  }

  /// Every homeserver that cannot be forwarded now, with why: said under *Needs you*, since a Matrix
  /// client here cannot reach it until it is.
  List<({String machine, String project, String words})> get refused =>
      <({String machine, String project, String words})>[
        for (final each in _settings.homeservers)
          if (_problems[_key(each.machine, each.project)] case final words?)
            (machine: each.machine, project: each.project, words: words),
      ];

  /// Tries [project]'s homeserver on [machine] again, as remembered.
  Future<void> retry(Machine machine, String project) async {
    final kept = _settings.homeservers
        .where((each) => each.machine == machine.name && each.project == project)
        .firstOrNull;
    if (kept != null) await _raiseFor(machine, project, kept.port);
  }

  /// Why [project]'s homeserver on [machine] is not forwarded, or null.
  String? problemOf(Machine machine, String project) => _problems[_key(machine.name, project)];

  /// Holds [project]'s homeserver on [machine] forwarded on [port] from now on, and remembers it.
  Future<void> hold(Machine machine, String project, int port) async {
    if (machine.hostCard != null && port != machine.hostCard!.matrixPort) {
      throw const ForwardRefused('Use the fixed Matrix port from this machine card.');
    }
    await _settings.rememberHomeserver(machine.name, project, port);
    await _raiseFor(machine, project, port);
  }

  /// Raises again what was joined before, for the machines in [machines], and keeps looking.
  Future<void> restore(Machines machines) async {
    tunnels = machines.tunnels;
    for (final each in _settings.homeservers) {
      final machine = machines.all.where((m) => m.name == each.machine).firstOrNull;
      if (machine != null) await _raiseFor(machine, each.project, each.port);
    }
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
      final machine = machines.all.where((m) => m.name == each.machine).firstOrNull;
      if (machine == null) continue;
      final key = _key(each.machine, each.project);
      if (_held.containsKey(key) && await _answers(each.port)) continue;
      await _held.remove(key)?.close();
      await _raiseFor(machine, each.project, each.port);
    }
  }

  /// Raises [project]'s forward on [machine], **once at a time for each**: a second ask while one is
  /// being raised waits for that one rather than raising a second on the same port.
  Future<void> _raiseFor(Machine machine, String project, int port) {
    final key = _key(machine.name, project);
    final underway = _raising[key];
    if (underway != null) return underway;
    // A block, not an arrow: `remove` answers the very future being completed, which whenComplete
    // would wait for, and so never complete.
    final raising = _raiseOnce(key, machine, port).whenComplete(() {
      _raising.remove(key);
    });
    _raising[key] = raising;
    return raising;
  }

  Future<void> _raiseOnce(String key, Machine machine, int port) async {
    if (machine.hostCard case final card?) {
      final owner = tunnels;
      if (port != card.matrixPort) {
        _problems[key] = 'The remembered Matrix port differs from this machine card.';
      } else if (owner == null) {
        _problems[key] = 'The shared machine connection is unavailable.';
      } else if (await owner.raiseFor(machine)) {
        _problems.remove(key);
      } else {
        _problems[key] = owner.of(machine)?.problem ?? 'The machine connection could not be reached.';
      }
      if (!_disposed) notifyListeners();
      return;
    }
    if (_held.containsKey(key) && await _answers(port)) return;
    await _held.remove(key)?.close();
    try {
      final raised = await _raise(machine, port);
      // Closed meanwhile: nobody would ever take this one down.
      if (_disposed) {
        await raised.close();
        return;
      }
      _held[key] = raised;
      _problems.remove(key);
    } on ForwardRefused catch (refused) {
      _problems[key] = refused.words;
    } on Object catch (error) {
      _problems[key] = 'The homeserver could not be forwarded: $error';
    }
    if (!_disposed) notifyListeners();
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
    _looking?.cancel();
    for (final each in _held.values) {
      unawaited(each.close());
    }
    _held.clear();
    super.dispose();
  }
}
