import 'trace/ended_span.dart';
import 'trace/trace.dart';

/// Keeps every ended span for a test.
///
/// The root of an action ends [Trace.idle] after its last span, so a widget test lets that time pass; and it calls
/// [stop] before its end, else the timers of an action still going on fail it.
class KeptSpans implements TraceSink {
  /// Listens from now on.
  KeptSpans.start() {
    Trace.sink = this;
  }

  /// The spans, in the order they ended.
  final spans = <EndedSpan>[];

  /// The one span called [name].
  EndedSpan named(String name) => spans.singleWhere((each) => each.name == name);

  @override
  void ended(EndedSpan span) => spans.add(span);

  /// Listens no longer.
  void stop() {
    if (identical(Trace.sink, this)) Trace.sink = null;
  }
}
