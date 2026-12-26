import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart' show ValueListenable;

import '../wire/daemon_exception.dart';
import '../wire/limit_factors.dart';
import 'loopback_carrier.dart' show ServicePlace;

/// A relay's process, read from its start, so that its end is seen while nobody uses it. Given a marker, what it writes
/// begins after that line: all before it, such as the words a login profile prints, is dropped.
class WatchedRelay implements Process {
  /// Watches the process, whose way in is done once it wrote the line `marker`, or at once without one.
  WatchedRelay(this._process, {String? marker}) : _marker = marker == null ? null : utf8.encode('$marker\n') {
    // Who does not wait for the login still sees the relay end.
    _login.future.ignore();
    if (_marker == null) _begin();
    _reading = _process.stdout.listen(_read, onError: _failed, onDone: _outputEnded);
    _process.stderr.listen(_hear, onError: (Object _) {}, onDone: _errorsEnded);
    void exited(Object? _) {
      _exited = true;
      // Its marker and answer may still be on their way: until then its output's end tells.
      if (_reached || _outputOver) _end();
    }

    _process.exitCode.then<void>(exited, onError: exited);
  }

  /// The most that may come before the marker, and the most kept while nobody reads.
  static const most = 64 * 1024;

  final Process _process;
  final List<int>? _marker;
  late final StreamSubscription<List<int>> _reading;
  final _login = Completer<void>();
  final _onOver = <void Function()>[];
  var _kept = <int>[];
  bool _full = false;
  bool _outputOver = false;
  final _errors = <int>[];
  final _errorsOver = Completer<void>();
  bool _exited = false;
  bool _killed = false;

  /// Ends once its way in is done, or it ended before ([reached] tells which); fails with what [refuse] was told.
  Future<void> get login => _login.future;

  /// Whether its way in was done and the relay began.
  bool get reached => _reached;
  bool _reached = false;

  /// Whether it ended or was told to.
  bool get over => _over;
  bool _over = false;

  /// Tells [then] at once when it is over, or now where it is.
  void whenOver(void Function() then) => _over ? then() : _onOver.add(then);

  /// The last of what it said on its error output until now.
  String get said => utf8.decode(_errors, allowMalformed: true).trim();

  /// What it said last, once it ended.
  Future<String> get lastWords async {
    await _errorsOver.future.timeout(const Duration(seconds: 1), onTimeout: () {});
    return said;
  }

  /// Ends it because its way in is not to be waited for, with [why] as the last of what it said.
  void refuse(Disconnected why) {
    if (_login.isCompleted) return;
    _login.completeError(why);
    _hear(utf8.encode('\n${why.message}'));
    kill();
  }

  late final StreamController<List<int>> _output = StreamController<List<int>>(
    onListen: () {
      // Part of the marker may be there: it is not the relay's, and is still needed to find the rest.
      if (_reached) _handOver();
      if (_outputOver) {
        unawaited(_output.close());
      } else if (_full) {
        _reading.resume();
      }
      _full = false;
    },
    onPause: () => _reading.pause(),
    onResume: () => _reading.resume(),
    onCancel: () => _reading.cancel(),
  );

  late final StreamController<List<int>> _errorOutput = StreamController<List<int>>(
    onListen: () {
      if (_errors.isNotEmpty) _errorOutput.add(List.of(_errors));
      if (_errorsOver.isCompleted) unawaited(_errorOutput.close());
    },
  );

  void _begin() {
    _reached = true;
    _login.complete();
  }

  void _handOver() {
    if (_kept.isNotEmpty) _output.add(_kept);
    _kept = [];
  }

  void _read(List<int> bytes) {
    if (_reached && _output.hasListener) return _output.add(bytes);
    if (!_reached && _login.isCompleted) return;
    final before = _kept.length;
    _kept.addAll(bytes);
    if (!_reached) {
      final marker = _marker!;
      // The marker may lie across two reads.
      final at = _find(marker, max(0, before - marker.length + 1));
      if (at < 0) {
        if (_kept.length <= most) return;
        _kept = [];
        return refuse(
          const Disconnected('The login printed more than 64 KiB before its connection began, so it was refused.'),
        );
      }
      _kept.removeRange(0, at + marker.length);
      _begin();
      if (_output.hasListener) _handOver();
      if (_exited) _end();
    }
    if (_kept.length > most && !_full) {
      _full = true;
      _reading.pause();
    }
  }

  int _find(List<int> marker, int from) {
    for (var at = from; at + marker.length <= _kept.length; at++) {
      var same = 0;
      while (same < marker.length && _kept[at + same] == marker[same]) {
        same++;
      }
      if (same == marker.length) return at;
    }
    return -1;
  }

  void _failed(Object error, StackTrace stack) {
    if (_output.hasListener) _output.addError(error, stack);
  }

  void _outputEnded() {
    _outputOver = true;
    if (_output.hasListener) unawaited(_output.close());
    _end();
  }

  void _hear(List<int> bytes) {
    if (_errorOutput.hasListener) _errorOutput.add(bytes);
    _errors.addAll(bytes);
    if (_errors.length > 8192) _errors.removeRange(0, _errors.length - 8192);
  }

  void _errorsEnded() {
    _errorsOver.complete();
    if (_errorOutput.hasListener) unawaited(_errorOutput.close());
  }

  void _end() {
    if (!_login.isCompleted) _login.complete();
    if (_over) return;
    _over = true;
    for (final each in _onOver) {
      each();
    }
    _onOver.clear();
  }

  /// Ends it, and by force where it does not end when asked, since it would stay behind the window.
  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) {
    if (_killed) return _process.kill(signal);
    _killed = true;
    final told = _process.kill(signal);
    Timer(machineWait(const Duration(seconds: 2)), () => _exited || _process.kill(ProcessSignal.sigkill));
    if (!_output.hasListener) {
      _outputOver = true;
      unawaited(_reading.cancel());
    }
    _end();
    return told;
  }

  @override
  Future<int> get exitCode => _process.exitCode;

  @override
  int get pid => _process.pid;

  @override
  IOSink get stdin => _process.stdin;

  @override
  Stream<List<int>> get stdout => _output.stream;

  @override
  Stream<List<int>> get stderr => _errorOutput.stream;
}

/// A relay to a service with the place it holds, null where its way bounds none.
typedef PlacedRelay = ({WatchedRelay relay, ServicePlace? place});

/// Starts one relay to wait ready; once `abandoned` completes nobody waits for it any more.
typedef StartReadyRelay = Future<PlacedRelay> Function(Future<void> abandoned);

/// The relays that wait ready for one service, as many as a setting says: a request takes one, and the next is started.
/// **None waits before [hold] or after [letGo]**, and one that ended is never handed out.
class ReadyRelays {
  /// Takes how many are to wait, and after what time an unused one is replaced, null for never.
  ReadyRelays(this._wanted, {this._renewAfter});

  final ValueListenable<int> _wanted;
  final Duration? _renewAfter;
  StartReadyRelay? _start;
  final _ready = <PlacedRelay>[];
  final _starting = <Completer<void>>{};
  int _failures = 0;
  Timer? _again;

  /// Has relays of [start] wait ready from now on; where some do already, nothing changes.
  void hold(StartReadyRelay start) {
    if (_start != null) return;
    _start = start;
    _wanted.addListener(_fill);
    _fill();
  }

  /// One that waits ready, its place its own from here, or null where none does; the next is started.
  PlacedRelay? take() {
    if (_ready.isEmpty) return null;
    final first = _ready.removeAt(0);
    first.place?.keep();
    _failures = 0;
    _fill();
    return first;
  }

  /// Ends every one that waits or is being started, and starts none any more.
  void letGo() {
    if (_start == null) return;
    _start = null;
    _wanted.removeListener(_fill);
    _again?.cancel();
    _again = null;
    _failures = 0;
    for (final each in _starting) {
      each.complete();
    }
    _starting.clear();
    while (_ready.isNotEmpty) {
      _ready.removeLast().relay.kill();
    }
  }

  void _fill() {
    final start = _start;
    if (start == null) return;
    while (_starting.isNotEmpty && _ready.length + _starting.length > _wanted.value) {
      final last = _starting.last;
      _starting.remove(last);
      last.complete();
    }
    while (_ready.length > _wanted.value) {
      _ready.removeLast().relay.kill();
    }
    // One that is refused at once sets the pause within this loop.
    while (_again == null && _ready.length + _starting.length < _wanted.value) {
      unawaited(_startOne(start));
    }
  }

  Future<void> _startOne(StartReadyRelay start) async {
    final abandoned = Completer<void>();
    _starting.add(abandoned);
    PlacedRelay? made;
    try {
      made = await start(abandoned.future);
    } on Object {
      // Said by the request that then starts a relay of its own and meets the same.
    }
    if (!_starting.remove(abandoned)) {
      made?.relay.kill();
      return;
    }
    if (made == null || made.relay.over) return _later();
    if (_ready.length >= _wanted.value) {
      made.relay.kill();
      return;
    }
    final one = made;
    _ready.add(one);
    final renewal = switch (_renewAfter) {
      final after? => Timer(after, () {
        if (!_ready.remove(one)) return;
        one.relay.kill();
        _failures = 0;
        _fill();
      }),
      null => null,
    };
    one.relay.whenOver(() {
      renewal?.cancel();
      if (!_ready.remove(one)) return;
      one.relay.kill();
      _later();
    });
  }

  /// Fills up after a pause, longer after each failure in a row, so a host that refuses is not asked in a loop.
  void _later() {
    if (_again != null || _start == null) return;
    final seconds = _failures < 6 ? 1 << _failures : 60;
    _failures++;
    _again = Timer(retryWait(Duration(seconds: seconds)), () {
      _again = null;
      _fill();
    });
  }
}
