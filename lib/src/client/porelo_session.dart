import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:porelo_block/trace.dart';
import 'package:porelo_contracts_wire/wire.dart';

import '../wire/backend.dart';
import '../wire/daemon_exception.dart';
import '../wire/daemon_transport.dart';
import '../wire/limit_factors.dart';
import '../wire/traced_transport.dart';
import 'models/contract_capabilities.dart';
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

  /// Told each call that was answered here since the machine does not offer it: what still asks for one shows here, as it
  /// never reaches the machine.
  @visibleForTesting
  static void Function(String call)? notSent;

  /// What the machine last said it offers; null until it said, while every call goes to it.
  ContractCapabilities? offered;

  /// What [ask] answers over a transport of its own, within [within], or [answerWithin] where none is given. Once
  /// [abandoned] completes nobody waits for it any more, and its connection closes, which is what the machine is told
  /// by; [use] is the place it waits for where it is not a single call's.
  Future<A> call<A>(
    Future<A> Function(Transport transport) ask, {
    Duration? within,
    Future<void>? abandoned,
    RelayUse? use,
  }) async {
    final traced = TracedTransport(
      DaemonTransport(
        backend,
        within: serviceWait(within ?? answerWithin, machine: machine),
        abandoned: abandoned,
        use: use,
      ),
      machine,
    );
    final transport = _Named(traced, offered);
    try {
      final answer = await ask(transport);
      traced.answered();
      return answer;
    } on Object catch (error, trace) {
      traced.failed(error);
      Error.throwWithStackTrace(transport.said(error), trace);
    }
  }

  /// What [follow] answers over a transport of its own, each as it comes and without a deadline; canceled while it
  /// still waits for a place, it starts nothing.
  Stream<A> stream<A>(Stream<A> Function(Transport transport) follow) {
    final traced = TracedTransport(DaemonTransport(backend, within: answerWithin), machine);
    final transport = _Named(traced, offered);
    final told = follow(transport)
        .handleError((Object error, StackTrace trace) => Error.throwWithStackTrace(transport.said(error), trace));
    return Trace.sink == null ? told : _heard(told, traced);
  }

  /// [told] as it comes, telling [traced] how the stream went, also where it is left before its end.
  static Stream<A> _heard<A>(Stream<A> told, TracedTransport traced) {
    late final StreamSubscription<A> reading;
    late final StreamController<A> out;
    out = StreamController<A>(
      sync: true,
      onListen: () => reading = told.listen(
        (event) {
          traced.heard();
          out.add(event);
        },
        onError: (Object error, StackTrace trace) {
          traced.failed(error);
          out.addError(error, trace);
        },
        onDone: () {
          traced.answered();
          unawaited(out.close());
        },
      ),
      onPause: () => reading.pause(),
      onResume: () => reading.resume(),
      onCancel: () {
        traced.left();
        return reading.cancel();
      },
    );
    return out.stream;
  }
}

/// Remembers which call went over it, for the words of a method the machine does not have. A call of a function the
/// machine said it does not offer is answered here as one it does not have, and never reaches it.
class _Named implements Transport {
  _Named(this._to, this._offered);

  final Transport _to;
  final ContractCapabilities? _offered;
  String _call = '';

  @override
  Future<WireResponse> send(WireRequest request) {
    _call = request.call;
    if (_offered case final said? when !said.offers(request.contract)) {
      PoreloSession.notSent?.call(_call);
      return Future.error(FeatureNotSupported(_call), StackTrace.current);
    }
    return _to.send(request);
  }

  /// [error] as the window says it: a method the machine lacks disables that one feature.
  Object said(Object error) => switch (asTheWindowSaysIt(error)) {
    DaemonRefusal(isMethodNotFound: true) => FeatureNotSupported(_call),
    final said => said,
  };
}
