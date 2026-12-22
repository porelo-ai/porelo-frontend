import 'dart:async';

import 'package:porelo_contracts_wire/wire.dart';

import 'backend.dart';
import 'daemon_exception.dart';

/// Carries the generated clients' calls to one [Backend], each on a connection of its own.
class DaemonTransport implements Transport {
  /// Constructor taking where it is pointed, how long one answer may take, the place its connection waits for, and
  /// what completes once nobody waits for a one-off call any more; a stream says so itself.
  const DaemonTransport(this.backend, {required this.within, this.use, this.abandoned});

  /// Where this is pointed.
  final Backend backend;

  /// How long a one-off call may go unanswered. Never applied to a stream.
  final Duration within;

  /// The place a call waits for where its relay has places; null for the one its kind has.
  final RelayUse? use;

  /// Completes once nobody waits for a one-off call: its connection then closes, which is what the machine is told by.
  final Future<void>? abandoned;

  /// The watches the window holds while it watches a machine, each on a connection of its own for as long as it runs.
  static const watches = {'Watch', 'Prompts', 'Talk', 'Authorizations'};

  /// The streams without end that follow one thing among many, as many as the window follows.
  static const follows = {'WatchPullRequests', 'Tail', 'Shown'};

  @override
  Future<WireResponse> send(WireRequest request) async {
    final left = request.streaming ? request.left : abandoned;
    final connection = await backend.open(use: use ?? _useOf(request), abandoned: left);
    unawaited(left?.then<void>((_) => connection.close(), onError: (Object _) => connection.close()));
    final answer = await connection.send(
      request.method,
      request.target,
      headers: request.headers,
      body: request.body ?? const [],
      within: request.streaming ? null : within,
      bounded: !request.streaming,
    );
    return WireResponse(answer.status, {'content-type': ?answer.contentType}, answer.body);
  }

  static RelayUse _useOf(WireRequest request) => !request.streaming
      ? const RelayUse.call()
      : watches.contains(request.call)
      ? RelayUse.watch(request.call)
      : follows.contains(request.call)
      ? const RelayUse.follow()
      : const RelayUse.stream();
}

/// What a call over a [DaemonTransport] ended with, in the window's own terms: what the daemon refused, or a connection
/// that is lost. An answer that is none of its contract is an [UnreadableAnswer], never an empty one.
Object asTheWindowSaysIt(Object error) => switch (error) {
  ContractError(:final name, :final parameters) => DaemonRefusal(name, parameters),
  BrokenAnswer(why: NoAnswer.brokenOff) => const Disconnected('the stream ended without its last answer'),
  BrokenAnswer(why: NoAnswer.notTheContract, :final place) => UnreadableAnswer(
    'the answer is not its contract\'s${place == null || place.isEmpty ? '' : ' at $place'}',
  ),
  BrokenAnswer(:final why, :final place) => Disconnected(
    'the answer could not be read: ${why.name}${place == null || place.isEmpty ? '' : ' at $place'}',
  ),
  _ => error,
};
