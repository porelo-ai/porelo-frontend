import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the planner writes the planning save of {story}
///
/// The oldest save of the story still queued is written, and the planner announces the board.
Future<void> thePlannerWritesThePlanningSaveOf(WidgetTester tester, String story) async {
  World.planning.endSaveWritten(World.planning.queuedSaveOf(story));
  await World.settle(tester);
}
