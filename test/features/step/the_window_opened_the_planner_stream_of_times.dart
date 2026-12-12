import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the window opened the planner stream of {project} {times} times
///
/// The window reads a project's board only from its change stream: after a refusal for a changed story it opens the
/// stream anew and shows its first board, never a poll waited for or a whole read beside the stream.
Future<void> theWindowOpenedThePlannerStreamOfTimes(WidgetTester tester, String project, int times) async {
  expect(World.planning.opened[project], times);
}
