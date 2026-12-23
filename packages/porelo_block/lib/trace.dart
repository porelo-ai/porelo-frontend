/// The trace of what a person does in the window, carried through the code of the window and of a block compiled into it.
///
/// It knows neither OpenTelemetry nor a collector: the window sets `Trace.sink`, and without one nothing is recorded.
library;

export 'src/trace/ended_span.dart';
export 'src/trace/trace.dart';
export 'src/trace/trace_context.dart';
