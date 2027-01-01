import 'package:flutter_test/flutter_test.dart';

import 'e2e.dart';
import 'idea_walk.dart';

/// A rework as the planner's run names it: the task it runs in, the builder's own or a new one, when it began there,
/// and whether the rework itself ended, whatever that task ended before.
typedef Rework = ({String task, DateTime since, bool ended, String finished});

/// The rework in [repository] the planner's run of the story holds, the last one where there are more; null while no
/// task is bound to its offer. A repository of the walk holds one issue of the story.
Future<Rework?> theReworkIn(String repository) async {
  final entry = RegExp(
    r'^task (\S+) .* '
    '${RegExp.escape(repository)}'
    r' Reworking->.* atWork=(true|false) finished=(\S+) .*since=(\S+)$',
  );
  Rework? last;
  for (final line in await theRunsLines(Walk.story!)) {
    final found = entry.firstMatch(line);
    if (found == null) continue;
    final finished = found.group(3)!;
    last = (
      task: found.group(1)!,
      since: DateTime.parse(found.group(4)!),
      ended: found.group(2) == 'false' && finished != '-',
      finished: finished,
    );
  }
  return last;
}

/// Waits until the planner's run holds the rework in [repository] and porelo lists its task, and answers its container:
/// the builder's own where the rework goes on there, a new one where the person chose that. It is no new task for a
/// later step, and the driver's clean-up knows it.
Future<String> theReworksContainer(WidgetTester tester, String repository) async {
  Map<String, dynamic>? task;
  await pumpUntil(
    tester,
    () async {
      final rework = await theReworkIn(repository);
      if (rework == null) return false;
      task = (await theProjectsTasks()).where((each) => each['task'] == rework.task).firstOrNull;
      return task != null;
    },
    timeout: Walk.taskDeadline,
    what: "the planner's run to hold the rework in $repository, in a task porelo lists",
  );
  final container = theContainerOf(task!);
  noteForTheCleanUp([task!]);
  noteStep(
    '   the rework in $repository ${Walk.builders.contains(container) ? "goes on in its builder's task" : 'runs in a new task'}, $container',
  );
  Walk.tasksBefore = {...Walk.tasksBefore, container};
  return container;
}

/// Waits until the planner's run says the rework of [issue] in [repository] ended, at most [Walk.taskDeadline]; fails
/// fast where the same failure is read three times in a row. Porelo's word on the container is not asked: a builder's
/// reads as ended before the rework goes on in it.
Future<void> untilTheReworkEnds(WidgetTester tester, String issue, String repository) async {
  final by = DateTime.now().add(Walk.taskDeadline);
  String? last;
  var again = 0;
  while (true) {
    final rework = await theReworkIn(repository);
    if (rework != null && rework.ended) {
      noteStep('   the rework of $issue ended, finished=${rework.finished}');
      return;
    }
    final failure = rework == null
        ? "the planner's run names no rework in $repository"
        : await probeHolds(['attention', issue, 'NONE'])
        ? null
        : 'the planner raises attention on $issue';
    again = failure != null && failure == last ? again + 1 : 1;
    last = failure;
    if (failure != null && again >= 3) {
      fail('the rework of $issue did not end, and the same failure came three times: $failure');
    }
    if (DateTime.now().isAfter(by)) {
      fail('the rework of $issue did not end within ${Walk.taskDeadline.inMinutes} minutes');
    }
    await pumpFor(tester, const Duration(seconds: 20));
  }
}

/// Whether the push of the rework in [repository], run in [container], was forwarded already, as in a step taken up
/// again: the last push that arrived since the rework began is on a branch its task's work was forwarded to. The
/// builder's own push, forwarded before, arrived earlier and does not count.
Future<bool> theReworkWasForwarded(String container, String repository) async {
  final rework = await theReworkIn(repository);
  if (rework == null) return false;
  final pushed = await theLastArrivalOf(container, rework.since);
  final task = await theTask(container);
  return pushed != null &&
      (task['waiting'] as int? ?? 0) == 0 &&
      (task['landed'] as List? ?? const []).any((each) => each is Map && each['commit'] == pushed);
}
