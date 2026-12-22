import 'dart:async';

import 'package:porelo_contracts_wire/wire.dart';

import '../wire/backend.dart';
import '../wire/daemon_exception.dart';
import '../wire/daemon_transport.dart';
import '../wire/limit_factors.dart';
import 'refusals.dart';

/// The one session of a daemon, over which every area of the client makes the generated clients' calls.
///
/// One [Backend] per instance. Every call opens its own connection, so a stream is left without disturbing anything
/// else.
class PoreloSession {
  /// Constructor taking where it is pointed and how long a single call may go unanswered.
  PoreloSession(this.backend, this.answerWithin, this.machine);

  /// Where this is pointed.
  final Backend backend;

  /// How long a single call may go unanswered. Never applied to a stream.
  final Duration answerWithin;

  /// The machine whose factors its calls' bounds follow; this computer's for null.
  final String? machine;

  /// What [ask] answers over a transport of its own, within [within], or [answerWithin] where none is given. Once
  /// [abandoned] completes nobody waits for it any more, and its connection closes, which is what the machine is told
  /// by; [use] is the place it waits for where it is not a single call's.
  Future<A> call<A>(
    Future<A> Function(Transport transport) ask, {
    Duration? within,
    Future<void>? abandoned,
    RelayUse? use,
  }) async {
    final transport = _Named(
      DaemonTransport(
        backend,
        within: serviceWait(within ?? answerWithin, machine: machine),
        abandoned: abandoned,
        use: use,
      ),
    );
    try {
      return await ask(transport);
    } on Object catch (error, trace) {
      Error.throwWithStackTrace(transport.said(error), trace);
    }
  }

  /// What [follow] answers over a transport of its own, each as it comes and without a deadline; canceled while it
  /// still waits for a place, it starts nothing.
  Stream<A> stream<A>(Stream<A> Function(Transport transport) follow) {
    final transport = _Named(DaemonTransport(backend, within: answerWithin));
    return follow(transport)
        .handleError((Object error, StackTrace trace) => Error.throwWithStackTrace(transport.said(error), trace));
  }
}

/// Remembers which call went over it, for the words of a method the machine does not have.
class _Named implements Transport {
  _Named(this._to);

  final Transport _to;
  String _call = '';

  @override
  Future<WireResponse> send(WireRequest request) {
    _call = request.call;
    return _to.send(request);
  }

  /// [error] as the window says it: a method the machine lacks disables that one feature.
  Object said(Object error) => switch (asTheWindowSaysIt(error)) {
    DaemonRefusal(isMethodNotFound: true) => FeatureNotSupported(_call),
    final said => said,
  };
}
