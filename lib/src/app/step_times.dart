/// How long a step of a run takes and how much of the run is left: one rule for a host's preparation and for an
/// installation run.
library;

/// [seconds] in short words.
String shortTime(int seconds) => seconds < 60 ? '$seconds s' : '${(seconds / 60).ceil()} min';

/// What is said of a step that runs longer than its [usual] seconds; null while it does not, or where either is unknown.
String? overrunWords({required int? running, required int? usual}) =>
    running == null || usual == null || running <= usual
    ? null
    : 'taking longer than the usual ${shortTime(usual)}, running for ${shortTime(running)}';

/// What is left of a step of [usual] seconds that has run for [running]; never below zero.
int? stepTimeLeft({required int running, required int? usual}) =>
    usual == null ? null : (usual - running).clamp(0, usual);

/// The seconds of all the steps ahead, or null where one of them has no estimate.
int? timeAhead(Iterable<int?> usual) =>
    usual.fold(0, (total, seconds) => total == null || seconds == null ? null : total + seconds);

/// The words for [left] seconds: in all, or after the running step where that one is overdue.
String? timeLeftWords(int? left, {required bool overdue}) =>
    left == null ? null : 'about ${shortTime(left)} left ${overdue ? 'after this step' : 'in all'}';
