/// An error reply from the daemon.
///
/// Errors are answers, not faults. `HOLDS_WORK` from a stop, a clearance refused because the task
/// is gone, a method an older backend does not have - each is something the interface has to
/// show, so each arrives here with its name intact rather than flattened into a message.
class DaemonRefusal implements Exception {
  /// The error's name, such as `NoSuchLog`: what a caller matches one refusal on.
  final String name;

  /// Whatever the service sent with it.
  final Map<String, dynamic> parameters;

  /// Constructor with the error's name and parameters.
  const DaemonRefusal(this.name, [this.parameters = const {}]);

  /// Whether this is the service saying it has no such method.
  ///
  /// The signal a client degrades on: a backend older than this build answers it for anything
  /// added since, and the right response is to disable that one feature rather than to fail.
  bool get isMethodNotFound => name == 'MethodNotFound';

  @override
  String toString() => parameters.isEmpty ? name : '$name $parameters';
}

/// Why a connection failed, separate from its transport diagnostic.
enum DisconnectionReason {
  /// No service could be reached at the socket.
  socketUnavailable,

  /// A call passed its answer deadline.
  timedOut,

  /// The connection ended or could no longer carry replies.
  connectionClosed,

  /// The relay process could not be started.
  relayNotStarted,

  /// The caller left before the connection could be opened.
  noLongerWanted,

  /// The machine's setup or transport supplied words already meant for a person.
  setupRefused,

  /// It answered, and the answer is not what its contract says.
  answerUnreadable,
}

/// The connection failed, or ended before the call was answered.
///
/// Distinct from [DaemonRefusal] on purpose: one means the far end refused, the other means it
/// is not there. An interface must show a lost tunnel as a disconnection and never as a machine
/// with nothing running on it.
class Disconnected implements Exception {
  /// The full diagnostic, which may contain a socket path or a platform error.
  final String message;

  /// What happened, without interpreting the diagnostic's wording.
  final DisconnectionReason reason;

  /// Constructor retaining the diagnostic and the kind of disconnection.
  const Disconnected(this.message, {this.reason = DisconnectionReason.connectionClosed});

  /// Plain words for a status line; setup refusals retain the words supplied for a person.
  String get reasonWords => switch (reason) {
    DisconnectionReason.socketUnavailable => 'no service answers at its socket',
    DisconnectionReason.timedOut => 'the call was not answered in time',
    DisconnectionReason.connectionClosed => 'the connection closed',
    DisconnectionReason.relayNotStarted => 'the relay program could not be started',
    DisconnectionReason.noLongerWanted => 'the connection is no longer wanted',
    DisconnectionReason.setupRefused => message,
    DisconnectionReason.answerUnreadable => 'its answer could not be read',
  };

  @override
  String toString() => 'Disconnected: $message';
}

/// A call answered with something else than its contract says. Nothing of the answer is used, and the machine is there:
/// where one call of many ends so, the others go on.
class UnreadableAnswer extends Disconnected {
  /// Constructor taking the diagnostic, which names the member at fault and never what it held.
  const UnreadableAnswer(super.message) : super(reason: DisconnectionReason.answerUnreadable);

  @override
  String toString() => 'Its answer could not be read: $message';
}
