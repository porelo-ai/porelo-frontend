import '../wire/traced_transport.dart';
import 'window_log.dart';

/// Has each request to a machine's `porelod` told in the window's log at DEBUG, with a line where it starts and one
/// where it ends.
///
/// The two lines are a form others read: `step=<n> <contract>/<call> start`, with `stream` behind it for one without an
/// end of its own, and `step=<n> <contract>/<call> end result=<ok|failed|canceled> ms=<n>`.
void logCalls() => CallSteps.told = (step, machine) {
  final call = 'step=${step.number} ${step.call}';
  switch (step.end) {
    case null:
      windowLog.debug(
        '$call start${step.endless ? ' stream' : ''}',
        machine: machine,
        sent: 'A request to a machine started.',
      );
    case (:final result, :final took):
      windowLog.debug(
        '$call end result=${result.name} ms=${took.inMilliseconds}',
        machine: machine,
        sent: 'A request to a machine ended.',
      );
  }
};
