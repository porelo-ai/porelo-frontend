import 'package:porelo_block/trace.dart';
import 'package:porelo_contracts_wire/wire.dart';

import 'daemon_exception.dart';
import 'daemon_transport.dart';

/// Opens a client span for each call to a machine's porelod and sends the call with it.
///
/// The transport sees bytes alone, so whoever reads the answer says how the call ended. Without a sink of [Trace] it
/// only hands the call on.
class TracedTransport implements Transport {
  /// Takes what carries the calls and the machine they go to; null for this computer's own.
  TracedTransport(this._to, this._machine);

  final Transport _to;
  final String? _machine;
  TraceSpan? _span;
  bool _endless = false;

  @override
  Future<WireResponse> send(WireRequest request) {
    if (Trace.sink == null) return _to.send(request);
    // One before this over the same transport was answered, else its error had ended the work.
    answered();
    _endless =
        request.streaming &&
        (DaemonTransport.watches.contains(request.call) || DaemonTransport.follows.contains(request.call));
    // A stream without end outlives the press it was opened in.
    return _endless ? Trace.apart('watch', () => _send(request)) : _send(request);
  }

  Future<WireResponse> _send(WireRequest request) {
    final span = _span = Trace.start(
      '${request.contract}/${request.call}',
      kind: TraceKind.client,
      attributes: {
        TraceKey.target: 'porelod',
        TraceKey.rpcSystem: 'http',
        TraceKey.rpcService: request.contract,
        TraceKey.rpcMethod: request.call,
      },
    );
    return span.run(() {
      if (_machine case final machine?) Trace.reaches(machine);
      final context = span.context;
      return _to.send(context == null ? request : request.traced(context.traceparent, context.tracestate));
    });
  }

  /// An event of a stream was read: one without end counts as answered by its first.
  void heard() {
    if (_endless) answered();
  }

  /// The whole answer was read.
  void answered() => _end('ok');

  /// Nobody waits for the answer any more.
  void left() => _end('left');

  /// The call ended with [error]: a refusal of the machine by its name, anything else by its type.
  void failed(Object error) {
    final said = asTheWindowSaysIt(error);
    if (said is Disconnected && said.reason == DisconnectionReason.noLongerWanted) return left();
    final name = said is DaemonRefusal ? said.name : '${said.runtimeType}';
    _span?.set(TraceKey.errorType, name);
    _end(name);
  }

  void _end(String outcome) {
    _span
      ?..set(TraceKey.callOutcome, outcome)
      ..end();
    _span = null;
  }
}
