import 'dart:math';

import 'package:flutter/foundation.dart';

/// Which trace a call belongs to and which span asked for it, as the W3C's Trace Context names them.
@immutable
class TraceContext {
  const TraceContext._(this.traceId, this.spanId, {required this.sampled, this.tracestate});

  /// The first span of a new trace.
  factory TraceContext.root() => TraceContext._(_id(16), _id(8), sampled: true);

  /// Another span of this trace.
  TraceContext child() => TraceContext._(traceId, _id(8), sampled: sampled, tracestate: tracestate);

  /// Reads the two headers; null where [traceparent] is absent, malformed or holds an id of zeros. A [tracestate] that
  /// is none is left out.
  static TraceContext? parse(String? traceparent, [String? tracestate]) {
    final parts = _form.firstMatch(traceparent ?? '');
    if (parts == null) return null;
    final [version, traceId, spanId, flags, more] = parts.groups(const [1, 2, 3, 4, 5]);
    if (version == 'ff' || version == '00' && more!.isNotEmpty) return null;
    if (_zeros.hasMatch(traceId!) || _zeros.hasMatch(spanId!)) return null;
    return TraceContext._(
      traceId,
      spanId,
      sampled: int.parse(flags!, radix: 16).isOdd,
      tracestate: tracestate != null && _state.hasMatch(tracestate) ? tracestate : null,
    );
  }

  static final _form = RegExp(r'^([0-9a-f]{2})-([0-9a-f]{32})-([0-9a-f]{16})-([0-9a-f]{2})((?:-.*)?)$');
  static final _zeros = RegExp(r'^0+$');
  static final _state = RegExp(r'^[\x20-\x7e]{1,512}$');
  static final _random = Random.secure();

  static String _id(int bytes) {
    for (;;) {
      final id = [for (var i = 0; i < bytes; i++) _random.nextInt(256).toRadixString(16).padLeft(2, '0')].join();
      if (!_zeros.hasMatch(id)) return id;
    }
  }

  /// The trace's id, 32 hexadecimal digits.
  final String traceId;

  /// The span's id, 16 hexadecimal digits.
  final String spanId;

  /// Whether the trace is recorded.
  final bool sampled;

  /// The header `tracestate`, or null for none.
  final String? tracestate;

  /// The header `traceparent`.
  String get traceparent => '00-$traceId-$spanId-${sampled ? '01' : '00'}';

  @override
  bool operator ==(Object other) =>
      other is TraceContext &&
      other.traceId == traceId &&
      other.spanId == spanId &&
      other.sampled == sampled &&
      other.tracestate == tracestate;

  @override
  int get hashCode => Object.hash(traceId, spanId, sampled, tracestate);

  @override
  String toString() => traceparent;
}
