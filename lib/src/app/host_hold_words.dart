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

/// When [hold] began and who set it, as a clause after the sentence's verb; empty where the machine said neither.
String _sinceBy(StartsHold hold) {
  final since = hold.sinceTime == null ? '' : ' since ${hostHoldTime(hold.sinceTime!)}';
  final by = holdSetterWords(hold.by);
  return '$since${by.isEmpty ? '' : ', set by $by'}';
}

/// Who set a hold, from the machine's `<kind>:<id>`, in words; one this build does not know is shown as it came.
String holdSetterWords(String? by) => switch (by) {
  null || '' => '',
  'person:cli' => 'you on the command line',
  'person:socket' => 'you',
  'host:porelo-host' => 'the host',
  final other => shownName(other, most: 200),
};

/// That everything on [host] was stopped, with when and by whom where the machine said it.
String emergencyHeldWords(String host, StartsHold hold) => 'Everything on $host was ${stoppedWords(hold)}';

/// When an emergency stop was set and by whom, as far as the machine said it: `stopped at 19:26, by you.`
String stoppedWords(StartsHold hold) {
  final at = hold.sinceTime == null ? '' : ' at ${hostHoldTime(hold.sinceTime!)}';
  final by = holdSetterWords(hold.by);
  return 'stopped$at${by.isEmpty ? '' : ', by $by'}.';
}

/// What an emergency stop's hold keeps back, and what still works while it stands.
const emergencyHoldsBack =
    'Work that runs unattended does not start until you lift the stop. Work you start and attend yourself still starts.';

/// What a hold the host set keeps back on [host]; only the host lifts it, so nothing here offers to.
String hostSetHoldWords(String host, StartsHold hold) {
  String reason(String word) => switch (word) {
    'lock' => 'your account there is locked',
    'down' => 'the host was taken down',
    _ => shownName(word),
  };
  final why = hold.reasons.map(reason).where((each) => each.isNotEmpty).join(' and ');
  return 'The host holds $host${_sinceBy(hold)}${why.isEmpty ? '' : ', because $why'}: nothing that runs with nobody '
      'attending starts there. Only the host lifts it; nothing here can.';
}

/// The title of a held host's row in *Needs you*: the kind that needs the person most, an emergency stop's first.
String heldTitle(List<StartsHold> holds) => holds.any((each) => each.isEmergency)
    ? 'Emergency stop'
    : holds.any((each) => each.isRestart)
    ? 'Restarted'
    : holds.any((each) => each.isHost)
    ? 'Held by the host'
    : 'Held';

/// Each hold of [host] in one sentence, an emergency stop's and the host's before a restart's, for a row's details.
String heldDetails(String host, List<StartsHold> holds, {DateTime? restartedAt}) => [
  for (final hold in holds.where((each) => each.isEmergency)) '${emergencyHeldWords(host, hold)} $emergencyHoldsBack',
  for (final hold in holds.where((each) => each.isHost)) hostSetHoldWords(host, hold),
  for (final hold in holds.where((each) => each.isRestart))
    '${restartedWords(host, restartedAt ?? hold.sinceTime)} $heldWorkWords',
  for (final hold in holds.where((each) => !each.isKnown)) otherHoldWords(host, hold),
].join(' ');

/// That the holds of [host] other than [lifted] stay, each by its kind, for a confirmation that lifts [lifted] alone;
/// null where no other stands.
String? othersStayWords(String host, StartsHold lifted, List<StartsHold> standing) {
  String named(StartsHold hold) => hold.isEmergency
      ? 'an emergency stop'
      : hold.isRestart
      ? 'the restart'
      : hold.isHost
      ? 'the host'
      : shownName(hold.kind);
  final others = {
    for (final hold in standing.where((each) => each.id != lifted.id || each.kind != lifted.kind)) named(hold),
  };
  if (others.isEmpty) return null;
  return 'This lifts only this hold: ${others.join(' and ')} still holds back work that starts by itself on $host.';
}

/// The confirmation's question for lifting an emergency stop's hold.
String liftStopQuestion(String host) => 'Lift the stop on $host?';

/// What lifting an emergency stop's hold does, in the confirmation.
String liftStopReleases(String host) =>
    'Work that starts by itself may start on $host again, for every project of your account there. Nothing that was '
    'stopped starts by this: you start it again from its row.';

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
