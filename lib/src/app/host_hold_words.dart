import 'package:porelo_frontend/client.dart';

import 'start_refusals.dart' show shownName;

/// What a host's message about a restart says of what waits.
const heldWorkWords = 'Work it interrupted and work that starts by itself wait on this host until you let them go on.';

/// What Go on releases, in the confirmation.
const goOnReleases =
    'Work the restart interrupted continues, and work that starts by itself starts again, for every project of your '
    'account on this host.';

/// What Go on leaves alone, in the confirmation.
const goOnTouchesNoOther = 'Other accounts and other hosts are not touched.';

/// The confirmation's question.
String goOnQuestion(String host) => 'Let $host go on?';

/// [at] as the person reads it: the clock time where it is today, the date before it where it is not.
String hostHoldTime(DateTime at, {DateTime? now}) {
  String two(int value) => value.toString().padLeft(2, '0');
  final local = at.toLocal();
  final today = now ?? DateTime.now();
  final clock = '${two(local.hour)}:${two(local.minute)}';
  final sameDay = local.year == today.year && local.month == today.month && local.day == today.day;
  return sameDay ? clock : '${local.year}-${two(local.month)}-${two(local.day)} $clock';
}

/// That [host] was restarted, with the time where the host said it.
String restartedWords(String host, DateTime? at, {DateTime? now}) =>
    at == null ? '$host was restarted.' : '$host was restarted at ${hostHoldTime(at, now: now)}.';

/// That [host] holds back unattended starts for a reason of a kind this build does not know, by the host's word.
String otherHoldWords(String host, StartsHold hold) =>
    '$host holds back work that starts by itself: ${shownName(hold.kind)}'
    '${hold.sinceTime == null ? '' : ' since ${hostHoldTime(hold.sinceTime!)}'}.';

/// Why the page cannot say whether the host was restarted.
String restartNotKnownWords(String host) => 'It is not known whether $host was restarted: it does not answer.';

/// What became of [task] after a restart of its host, in words for its row and page; null where nothing is to be said:
/// a task no restart took, or one brought back, which is the running task itself. A word this build does not know is said
/// by itself.
String? afterRestartWords(Task task) {
  final why = shownName(task.afterRestartWhy, most: 200);
  final state = task.afterRestart;
  if (state == null || state == AfterRestart.back) return null;
  if (state == AfterRestart.held) return 'Interrupted by the restart: it waits for Go on.';
  if (state == AfterRestart.waiting) {
    return 'Go on was given and it waits${why.isEmpty ? '' : ' for $why'}; it continues by itself then, with no second '
        'Go on.';
  }
  if (state == AfterRestart.notBack) {
    return 'It did not come back after the restart${why.isEmpty ? '' : ': $why'}.';
  }
  if (state == AfterRestart.person) return 'The restart took it down, and it waits to be opened.';
  return 'After the restart: ${shownName(state.word)}.';
}

/// Whether [task] is one the person has to look at after a restart: it did not come back, or it waits to be opened, and
/// it does not run.
bool needsYouAfterRestart(Task task) =>
    !task.running && (task.afterRestart == AfterRestart.notBack || task.afterRestart == AfterRestart.person);
