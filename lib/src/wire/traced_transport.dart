import 'package:porelo_block/trace.dart';
import 'package:porelo_contracts_wire/wire.dart';

import 'daemon_exception.dart';
import 'daemon_transport.dart';

/// How a request to a machine's porelod ended.
enum CallResult {
  /// Its whole answer was read.
  ok,

  /// The machine refused it, or the way to the machine failed.
  failed,

  /// Nobody waits for its answer any more.
  canceled,
}

/// Tells of each request to a machine's porelod where it starts and where it ends.
///
/// The layer of the calls knows no log, so whoever keeps one sets [told].
abstract final class CallSteps {
  static void Function(CallStep step, String? machine)? _told;

  /// Takes each step with the machine it went to, null for this computer's own; null while nobody is told. Whoever is
  /// told first hears of the requests that run already, so none has an end alone.
  static set told(void Function(CallStep step, String? machine)? told) {
    _told = told;
    if (told == null) return;
    final running = List.of(_untold);
    _untold.clear();
    for (final (step, machine) in running) {
      told(step, machine);
    }
  }

  // The requests that started while nobody was told and run still.
  static final _untold = <(CallStep, String?)>[];

  static int _last = 0;

  static void _tell(CallStep step, String? machine) {
    if (_told case final told?) return told(step, machine);
    step.end == null ? _untold.add((step, machine)) : _untold.removeWhere((each) => each.$1.number == step.number);
  }
}

/// A request to a machine's porelod, as it starts or, with `end`, as it ends.
///
/// `number` is the same at both and counts from 1 for each run of the window, `call` is `<contract>/<call>`, and
/// `endless` says that it is a stream without an end of its own.
typedef CallStep = ({int number, String call, bool endless, ({CallResult result, Duration took})? end});

/// Opens a client span for each call to a machine's porelod, sends the call with it, and tells [CallSteps] of it.
///
/// The transport sees bytes alone, so whoever reads the answer says how the call ended. Without a sink of [Trace] the
/// call is sent as it is.
class TracedTransport implements Transport {
  /// Takes what carries the calls and the machine they go to; null for this computer's own.
  TracedTransport(this._to, this._machine);

  final Transport _to;
  final String? _machine;
  TraceSpan? _span;
  bool _endless = false;
  CallStep? _step;
  final _since = Stopwatch();

  @override
  Future<WireResponse> send(WireRequest request) {
    // One before this over the same transport was answered, else its error had ended the work.
    answered();
    _endless =
        request.streaming &&
        (DaemonTransport.watches.contains(request.call) || DaemonTransport.follows.contains(request.call));
    if (Trace.sink == null) {
      _begin(request);
      return _to.send(request);
    }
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
      _begin(request);
      final context = span.context;
      return _to.send(context == null ? request : request.traced(context.traceparent, context.tracestate));
    });
  }

  void _begin(WireRequest request) {
    final step = _step = (
      number: ++CallSteps._last,
      call: '${request.contract}/${request.call}',
      endless: _endless,
      end: null,
    );
    _since
      ..reset()
      ..start();
    CallSteps._tell(step, _machine);
  }

  void _over(CallResult result) {
    final step = _step;
    if (step == null) return;
    _step = null;
    final ended = (
      number: step.number,
      call: step.call,
      endless: step.endless,
      end: (result: result, took: _since.elapsed),
    );
    void tell() => CallSteps._tell(ended, _machine);
    final span = _span;
    span == null ? tell() : span.run(tell);
  }

  /// An event of a stream was read: for a trace, one without end counts as answered by its first.
  void heard() {
    if (_endless) _end('ok');
  }

  /// The whole answer was read.
  void answered() {
    _over(CallResult.ok);
    _end('ok');
  }

  /// Nobody waits for the answer any more.
  void left() {
    _over(CallResult.canceled);
    _end('left');
  }

  /// The call ended with [error]: a refusal of the machine by its name, anything else by its type.
  void failed(Object error) {
    final said = asTheWindowSaysIt(error);
    if (said is Disconnected && said.reason == DisconnectionReason.noLongerWanted) return left();
    final name = said is DaemonRefusal ? said.name : '${said.runtimeType}';
    _over(CallResult.failed);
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
