import 'package:porelo_block/trace.dart';

import 'otlp_json.dart';

/// The window's durations and errors as running totals, derived from the spans that ended.
class WindowMeasures {
  /// Counts from [since] on.
  WindowMeasures({required this.since});

  /// How many series it holds at most, over both durations; a further one is not counted.
  static const mostSeries = 1000;

  /// The upper bounds of the durations' buckets, in seconds.
  static const bounds = [0.005, 0.01, 0.025, 0.05, 0.075, 0.1, 0.25, 0.5, 0.75, 1, 2.5, 5, 7.5, 10, 30, 60, 300];

  static const _callKeys = [
    TraceKey.target,
    TraceKey.rpcService,
    TraceKey.rpcMethod,
    TraceKey.httpMethod,
    TraceKey.urlTemplate,
    TraceKey.callOutcome,
  ];

  /// When the counting began.
  final DateTime since;

  final _calls = <String, _Series>{};
  final _actions = <String, _Series>{};

  /// How many series it holds.
  int get series => _calls.length + _actions.length;

  /// Counts [span] where it is a call, or the root of an action.
  void take(EndedSpan span) {
    if (span.kind == TraceKind.client) {
      _add(_calls, _callKeys, span);
    } else if (span.parent == null && span.attributes.containsKey(TraceKey.action)) {
      _add(_actions, const [TraceKey.action], span);
    }
  }

  void _add(Map<String, _Series> all, List<TraceKey> keys, EndedSpan span) {
    final values = {for (final key in keys) key.name: ?span.attributes[key]};
    final name = '$values';
    if (!all.containsKey(name) && series >= mostSeries) return;
    (all[name] ??= _Series(values)).add(span);
  }

  /// Every measure with a value, as OTLP's JSON writes it at [now].
  List<Map<String, Object>> at(DateTime now) => [
    if (_calls.isNotEmpty) _durations('porelo.window.call.duration', _calls.values, now),
    if (_calls.values.any((each) => each.failed > 0))
      {
        'name': 'porelo.window.call.errors',
        'unit': '{error}',
        'sum': {
          'aggregationTemporality': _cumulative,
          'isMonotonic': true,
          'dataPoints': [
            for (final each in _calls.values)
              if (each.failed > 0) {..._point(each, now), 'asInt': '${each.failed}'},
          ],
        },
      },
    if (_actions.isNotEmpty) _durations('porelo.window.action.duration', _actions.values, now),
  ];

  static const _cumulative = 2;

  Map<String, Object> _point(_Series series, DateTime now) => {
    'attributes': otlpAttributes(series.attributes),
    'startTimeUnixNano': otlpTime(since),
    'timeUnixNano': otlpTime(now),
  };

  Map<String, Object> _durations(String name, Iterable<_Series> all, DateTime now) => {
    'name': name,
    'unit': 's',
    'histogram': {
      'aggregationTemporality': _cumulative,
      'dataPoints': [
        for (final each in all)
          {
            ..._point(each, now),
            'count': '${each.count}',
            'sum': each.sum,
            'bucketCounts': [for (final count in each.buckets) '$count'],
            'explicitBounds': bounds,
          },
      ],
    },
  };
}

class _Series {
  _Series(this.attributes);

  final Map<String, Object> attributes;
  final buckets = List<int>.filled(WindowMeasures.bounds.length + 1, 0);
  int count = 0;
  int failed = 0;
  double sum = 0;

  void add(EndedSpan span) {
    final seconds = span.end.difference(span.start).inMicroseconds / Duration.microsecondsPerSecond;
    final bucket = WindowMeasures.bounds.indexWhere((bound) => seconds <= bound);
    buckets[bucket < 0 ? buckets.length - 1 : bucket]++;
    count++;
    sum += seconds;
    if (span.failed) failed++;
  }
}
