import 'dart:async';

import '../wire/backend.dart';
import '../wire/limit_factors.dart';
import '../wire/varlink_connection.dart';
import '../wire/varlink_exception.dart';
import 'refusals.dart';

/// The one varlink session of a daemon, over which every area of the client calls.
///
/// One [Backend] per instance. Every call opens its own connection, because the framing has no request ids and a
/// connection therefore carries one call at a time.
class PoreloSession {
  /// Constructor taking where it is pointed, the interface agreed with it and how long a single call may go unanswered.
  PoreloSession(this.backend, this.interfaceName, this.answerWithin, this.machine);

  /// Where this is pointed.
  final Backend backend;

  /// Which interface was agreed with this backend.
  final String interfaceName;

  /// How long a single call may go unanswered. Never applied to a stream.
  final Duration answerWithin;

  /// The machine whose factors its calls' bounds follow; this computer's for null.
  final String? machine;

  /// The contract, read off this running backend.
  ///
  /// Served by the daemon itself, so it always matches what is answering - unlike a copy.
  Future<String> contract() async {
    final reply = await call('org.varlink.service.GetInterfaceDescription', {'interface': interfaceName}, false);
    final description = reply['description'];
    return description is String ? description : '';
  }

  /// One call on a connection of its own, answered within [within], or [answerWithin] where none is given; [qualify]
  /// puts the agreed interface before [method]. Once [abandoned] completes nobody waits for it any more, and its
  /// connection closes, which is what the machine is told by.
  Future<Map<String, dynamic>> call(
    String method, [
    Map<String, dynamic> parameters = const {},
    bool qualify = true,
    Duration? within,
    Future<void>? abandoned,
  ]) async {
    final connection = await backend.open(abandoned: abandoned);
    unawaited(abandoned?.then((_) => connection.close()));
    try {
      return await connection.call(
        qualify ? '$interfaceName.$method' : method,
        parameters,
        serviceWait(within ?? answerWithin, machine: machine),
      );
    } on VarlinkException catch (ex) {
      if (ex.isMethodNotFound) throw FeatureNotSupported(method);
      rethrow;
    } finally {
      await connection.close();
    }
  }

  /// The watches the window holds while it watches a machine, each on a connection of its own for as long as it runs.
  static const watches = {'Watch', 'Prompts', 'Talk', 'Authorizations'};

  /// The streams without end that follow one thing among many, as many as the window follows.
  static const follows = {'WatchPullRequests', 'Tail', 'Shown'};

  /// A stream on a connection of its own; canceled while it still waits for a place, it starts nothing.
  Stream<Map<String, dynamic>> callMore(String method, [Map<String, dynamic> parameters = const {}]) {
    final use = watches.contains(method)
        ? RelayUse.watch(method)
        : follows.contains(method)
        ? const RelayUse.follow()
        : const RelayUse.stream();
    final left = Completer<void>();
    final replies = StreamController<Map<String, dynamic>>();
    VarlinkConnection? connection;
    StreamSubscription<Map<String, dynamic>>? reading;
    replies.onListen = () => unawaited(() async {
      final VarlinkConnection opened;
      try {
        opened = await backend.open(use: use, abandoned: left.future);
      } on Object catch (error, stack) {
        if (!left.isCompleted) {
          replies.addError(error, stack);
          await replies.close();
        }
        return;
      }
      if (left.isCompleted) return unawaited(opened.close());
      connection = opened;
      reading = opened
          .callMore('$interfaceName.$method', parameters)
          .handleError(
            (Object error) => throw FeatureNotSupported(method),
            test: (dynamic error) => error is VarlinkException && error.isMethodNotFound,
          )
          .listen(
            replies.add,
            onError: replies.addError,
            onDone: () async {
              await opened.close();
              await replies.close();
            },
          );
      if (replies.isPaused) reading!.pause();
    }());
    replies.onPause = () => reading?.pause();
    replies.onResume = () => reading?.resume();
    replies.onCancel = () async {
      if (!left.isCompleted) left.complete();
      await reading?.cancel();
      await connection?.close();
    };
    return replies.stream;
  }
}
