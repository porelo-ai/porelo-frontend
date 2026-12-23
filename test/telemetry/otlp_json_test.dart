import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/trace.dart';
import 'package:porelo_frontend/src/telemetry/otlp_json.dart';
import 'package:porelo_frontend/src/telemetry/telemetry.dart';

import 'stand_in_collector.dart';

void main() {
  // Harm: a collector refuses the whole batch, or files a call under no trace, for one value written another way.
  test('a span is written as the JSON of OTLP wants it', () {
    final span = aCall('machine/Info', machines: {'secret-host'});
    final written = otlpSpan(span);
    expect(written, {
      'traceId': span.context.traceId,
      'spanId': span.context.spanId,
      'parentSpanId': '00f067aa0ba902b7',
      'name': 'machine/Info',
      'kind': 3,
      'startTimeUnixNano': '1893499200000000000',
      'endTimeUnixNano': '1893499200020000000',
      'attributes': isA<List<Object?>>(),
      'links': [
        {'traceId': span.link!.traceId, 'spanId': span.link!.spanId},
      ],
      'status': {'code': 2},
    });
    expect(
      written['attributes'],
      contains(
        equals(<String, Object>{
          'key': 'http.response.status_code',
          'value': {'intValue': '200'},
        }),
      ),
    );
    expect('$written', isNot(contains('secret-host')));
    expect(otlpSpan(anAction('home/open')).keys, isNot(anyOf(contains('parentSpanId'), contains('status'))));
  });

  // Harm: a line stands beside no trace, or names a machine to a collector.
  test('a line carries its trace and the type of its error, never its machine', () {
    final context = TraceContext.root();
    final line = SentLine(
      at: DateTime.utc(2030, 1, 1, 12),
      level: SentLevel.warn,
      words: 'A call failed.',
      context: context,
      machine: 'secret-host',
      errorType: 'Disconnected',
    );
    expect(otlpLine(line), {
      'timeUnixNano': '1893499200000000000',
      'severityNumber': 13,
      'severityText': 'WARN',
      'body': {'stringValue': 'A call failed.'},
      'attributes': [
        {
          'key': 'error.type',
          'value': {'stringValue': 'Disconnected'},
        },
      ],
      'traceId': context.traceId,
      'spanId': context.spanId,
    });
  });
}
