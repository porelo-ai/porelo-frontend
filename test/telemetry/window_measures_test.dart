import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/trace.dart';
import 'package:porelo_frontend/src/telemetry/window_measures.dart';

import 'stand_in_collector.dart';

void main() {
  final since = DateTime.utc(2030);
  final now = DateTime.utc(2030, 1, 2);

  Map<String, Object?> point(Map<String, Object> measure) =>
      (((measure['histogram'] ?? measure['sum'])! as Map<String, Object?>)['dataPoints']! as List<Object?>).single!
          as Map<String, Object?>;

  // Harm: a dashboard shows failures that never were, or a rate from totals that are none.
  test('calls and errors are running totals since one start', () {
    final measures = WindowMeasures(since: since)
      ..take(aCall('a', failed: false))
      ..take(aCall('a'))
      ..take(aCall('a'));
    final [duration, errors] = measures.at(now);
    expect(duration['name'], 'porelo.window.call.duration');
    expect((duration['histogram']! as Map<String, Object?>)['aggregationTemporality'], 2);
    expect(point(duration)['count'], '3');
    expect(point(duration)['sum'], closeTo(0.06, 1e-9));
    expect(point(duration)['startTimeUnixNano'], '1893456000000000000');
    final buckets = point(duration)['bucketCounts']! as List<Object?>;
    expect(buckets, hasLength((point(duration)['explicitBounds']! as List<Object?>).length + 1));
    expect(buckets[2], '3', reason: '20 ms lie above 10 and up to 25');
    expect(errors['name'], 'porelo.window.call.errors');
    expect(point(errors)['asInt'], '2');
    expect((errors['sum']! as Map<String, Object?>)['isMonotonic'], isTrue);
    expect(
      [for (final each in point(errors)['attributes']! as List<Object?>) (each! as Map<String, Object?>)['key']],
      ['porelo.target', 'rpc.service', 'rpc.method', 'http.request.method', 'url.template', 'porelo.call.outcome'],
      reason: 'a call to the planner is told by its method and route, one to porelod by its service and method',
    );
  });

  // Harm: a window open for weeks grows with every new name.
  test('the series are bounded in number', () {
    final measures = WindowMeasures(since: since);
    for (var i = 0; i < 3 * WindowMeasures.mostSeries; i++) {
      measures.take(anAction('page/$i'));
    }
    measures.take(anAction('page/0'));
    expect(measures.series, WindowMeasures.mostSeries);
    final [duration] = measures.at(now);
    final points = (duration['histogram']! as Map<String, Object?>)['dataPoints']! as List<Object?>;
    expect((points.first! as Map<String, Object?>)['count'], '2', reason: 'a known series goes on counting');
  });

  // Harm: a span inside an action counts as another action.
  test('only the root of an action is an action', () {
    final root = anAction('page/press');
    final inner = EndedSpan(
      name: root.name,
      kind: TraceKind.internal,
      context: root.context.child(),
      parent: root.context.spanId,
      link: null,
      start: root.start,
      end: root.end,
      attributes: root.attributes,
    );
    expect((WindowMeasures(since: since)..take(inner)).at(now), isEmpty);
  });
}
