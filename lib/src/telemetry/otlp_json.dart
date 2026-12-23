import 'package:porelo_block/trace.dart';

import 'telemetry.dart';

/// Who sends, as every message to a collector says it once.
class SendingWindow {
  /// Takes the window's version, this computer's name and the id of this start.
  const SendingWindow({required this.version, required this.host, required this.instance});

  /// The window's version.
  final String version;

  /// This computer's name.
  final String host;

  /// New at each start, since several windows send running totals to one collector.
  final String instance;

  /// OTLP's resource.
  Map<String, Object> get resource => {
    'attributes': otlpAttributes({
      'service.name': 'porelo-window',
      'service.version': version,
      'service.instance.id': instance,
      'host.name': host,
    }),
  };

  /// The body for `/v1/traces`.
  Map<String, Object> traces(Iterable<EndedSpan> spans) => {
    'resourceSpans': [
      {
        'resource': resource,
        'scopeSpans': [
          {
            'spans': [for (final span in spans) otlpSpan(span)],
          },
        ],
      },
    ],
  };

  /// The body for `/v1/logs`.
  Map<String, Object> logs(Iterable<SentLine> lines) => {
    'resourceLogs': [
      {
        'resource': resource,
        'scopeLogs': [
          {
            'logRecords': [for (final line in lines) otlpLine(line)],
          },
        ],
      },
    ],
  };

  /// The body for `/v1/metrics`, of [metrics] as OTLP writes each.
  Map<String, Object> metrics(List<Map<String, Object>> metrics) => {
    'resourceMetrics': [
      {
        'resource': resource,
        'scopeMetrics': [
          {'metrics': metrics},
        ],
      },
    ],
  };
}

/// [span] as OTLP's JSON writes it. The machines it reached are left out, and a link carries no attribute, since a
/// collector can neither check nor mask one there.
Map<String, Object> otlpSpan(EndedSpan span) => {
  'traceId': span.context.traceId,
  'spanId': span.context.spanId,
  'parentSpanId': ?span.parent,
  'name': span.name,
  'kind': switch (span.kind) {
    TraceKind.internal => 1,
    TraceKind.client => 3,
  },
  'startTimeUnixNano': otlpTime(span.start),
  'endTimeUnixNano': otlpTime(span.end),
  'attributes': otlpAttributes({for (final MapEntry(:key, :value) in span.attributes.entries) key.name: value}),
  if (span.link case final link?)
    'links': [
      {'traceId': link.traceId, 'spanId': link.spanId},
    ],
  if (span.failed) 'status': {'code': 2},
};

/// [line] as OTLP's JSON writes it. The machine it is about is left out.
Map<String, Object> otlpLine(SentLine line) => {
  'timeUnixNano': otlpTime(line.at),
  'severityNumber': line.level.number,
  'severityText': line.level.word,
  'body': {'stringValue': line.words},
  if (line.errorType case final type?) 'attributes': otlpAttributes({TraceKey.errorType.name: type}),
  if (line.context case final context?) ...{'traceId': context.traceId, 'spanId': context.spanId},
};

/// [values] as OTLP's list of keys and values; a whole number is written as text, as its JSON wants every 64-bit one.
List<Map<String, Object>> otlpAttributes(Map<String, Object> values) => [
  for (final MapEntry(:key, :value) in values.entries)
    {
      'key': key,
      'value': switch (value) {
        int() => {'intValue': '$value'},
        bool() => {'boolValue': value},
        _ => {'stringValue': '$value'},
      },
    },
];

/// [at] in nanoseconds since 1970, as text.
String otlpTime(DateTime at) => '${at.microsecondsSinceEpoch * 1000}';
