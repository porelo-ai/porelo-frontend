import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:math';

import 'package:porelo_block/trace.dart';

import '../wire/limit_factors.dart';
import 'collector_way.dart';
import 'otlp_json.dart';
import 'telemetry.dart';
import 'window_measures.dart';

/// One collector: whether it is there, what waits for it, and the sending, one request at a time.
class Collector {
  /// Looks for the collector behind [way] at once. [looked] is told after every look.
  Collector({required this.way, required this.window, required this.looked}) {
    unawaited(look());
    _every(const Duration(seconds: 5), () => unawaited(_send()));
    _every(const Duration(seconds: 30), () {
      _measuresDue = true;
      unawaited(_send());
    });
    _every(const Duration(seconds: 60), () => unawaited(look()));
  }

  /// How it is asked.
  final CollectorWay way;

  /// Who sends.
  final SendingWindow window;

  /// Told after every look, when [there] says what it found.
  final void Function(Collector collector) looked;

  /// How many records one request carries at most, and how many waiting ones are sent without waiting for the time.
  static const batch = 512;

  /// How many records wait at most.
  static const mostWaiting = 4096;

  final _waiting = ListQueue<_Waiting>();
  final _measures = WindowMeasures(since: DateTime.now().toUtc());
  final _timers = <Duration, Timer>{};
  bool _there = false;
  bool _busy = false;
  bool _failing = false;
  bool _measuresDue = false;
  bool _closed = false;
  int _dropped = 0;

  /// Whether it answered when it was last looked for.
  bool get there => _there;

  /// How many records wait for it.
  int get waiting => _waiting.length;

  /// How many records were dropped, for want of room or since they could not be sent. No line tells of it, since that
  /// line would be sent too.
  int get dropped => _dropped;

  /// Takes an ended span; its durations count even while the collector is away, since they are running totals.
  void span(EndedSpan span) {
    _measures.take(span);
    _take(span);
  }

  /// Takes a log line.
  void line(SentLine line) => _take(line);

  void _take(Object record) {
    if (_closed || !_there) return;
    _waiting.add(_Waiting(record));
    _bound();
    // After a failure only the time sends, else every further record would.
    if (_waiting.length >= batch && !_failing) unawaited(_send());
  }

  void _bound() {
    while (_waiting.length > mostWaiting) {
      _waiting.removeFirst();
      _dropped++;
    }
  }

  /// Each round reads the limits anew, since the machine gives them only once it is connected.
  void _every(Duration every, void Function() body) {
    _timers[every] = Timer(pollEvery(every, machine: way.machine), () {
      body();
      if (!_closed) _every(every, body);
    });
  }

  /// Looks whether the collector is there; while it is asked something already, that tells.
  Future<void> look() async {
    if (_busy || _closed) return;
    _busy = true;
    final there = await way.stands();
    _busy = false;
    if (_closed) return;
    _there = there;
    looked(this);
  }

  Future<void> _send() async {
    if (_busy || _closed || !_there) return;
    _busy = true;
    var taken = true;
    do {
      taken = await _sendBatch();
    } while (taken && !_closed && _waiting.length >= batch);
    if (taken && _measuresDue && !_closed) {
      _measuresDue = false;
      final measures = _measures.at(DateTime.now().toUtc());
      if (measures.isNotEmpty) taken = await _post('/v1/metrics', window.metrics(measures));
    }
    _busy = false;
    _failing = !taken;
    if (!taken) await look();
  }

  Future<bool> _sendBatch() async {
    final sent = [for (var i = min(batch, _waiting.length); i > 0; i--) _waiting.removeFirst()];
    final spans = sent.where((each) => each.record is EndedSpan).toList();
    final lines = sent.where((each) => each.record is SentLine).toList();
    final failed = <_Waiting>[];
    if (spans.isNotEmpty && !await _post('/v1/traces', window.traces(spans.map((each) => each.record as EndedSpan)))) {
      failed.addAll(spans);
    }
    if (lines.isNotEmpty && !await _post('/v1/logs', window.logs(lines.map((each) => each.record as SentLine)))) {
      failed.addAll(lines);
    }
    if (_closed) return false;
    for (final each in failed.reversed) {
      if (each.failed) {
        _dropped++;
      } else {
        _waiting.addFirst(each..failed = true);
      }
    }
    _bound();
    return failed.isEmpty;
  }

  Future<bool> _post(String path, Map<String, Object> body) => way.post(path, utf8.encode(jsonEncode(body)));

  /// Sends nothing more, closes its connection at once and drops what waits.
  void close() {
    _closed = true;
    _there = false;
    for (final timer in _timers.values) {
      timer.cancel();
    }
    way.close();
    _waiting.clear();
  }
}

/// A record on its way.
class _Waiting {
  _Waiting(this.record);

  /// An [EndedSpan] or a [SentLine].
  final Object record;

  /// Whether sending it failed once already.
  bool failed = false;
}
