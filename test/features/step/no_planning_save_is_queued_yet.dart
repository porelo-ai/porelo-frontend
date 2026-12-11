import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: no planning save is queued yet
///
/// The planner has taken no save into its queue, so it has answered none of the moves sent so far.
Future<void> noPlanningSaveIsQueuedYet(WidgetTester tester) async {
  // A step that releases the planner's answer before this one makes this fail, so the moves counted were sent unanswered.
  expect(World.planning.queuedSaves, isEmpty);
}
