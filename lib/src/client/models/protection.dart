import 'tasks.dart';

/// What a machine recorded of the protection of a task: with the task itself, and with each push and message that came
/// from it, so that it is known once the task is removed too.
class RecordedProtection {
  /// Constructor taking the machine's own answers; nothing said reads as weaker.
  const RecordedProtection({this.weaker = true, this.runtime, this.lacks});

  /// What its machine lists of [task] now, to keep beyond it; nothing known where it lists none.
  factory RecordedProtection.ofListed(Task? task) => task == null
      ? const RecordedProtection()
      : RecordedProtection(weaker: task.weaker, runtime: task.runtime, lacks: task.lacks);

  /// Reads what [stored] gave; whatever it does not say, or says unreadably, counts as not known.
  factory RecordedProtection.fromStored(Object? stored) => switch (stored) {
    {'weaker': false} => const RecordedProtection(weaker: false),
    {'runtime': final String runtime, 'lacks': final List<dynamic> lacks} when lacks.every((each) => each is String) =>
      RecordedProtection(runtime: runtime, lacks: lacks.cast<String>()),
    {'runtime': final String runtime} => RecordedProtection(runtime: runtime),
    _ => const RecordedProtection(),
  };

  /// What a settings file holds of it.
  Map<String, Object> get stored => {'weaker': weaker, 'runtime': ?runtime, 'lacks': ?lacks};

  /// Whether the task counts as weaker protected than Porelo's own tasks.
  final bool weaker;

  /// The runtime it ran under; null where none was recorded.
  final String? runtime;

  /// The protections it lacked; null where none was recorded, which is not *none*.
  final List<String>? lacks;
}
