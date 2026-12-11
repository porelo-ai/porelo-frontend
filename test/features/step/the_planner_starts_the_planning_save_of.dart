import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the planner starts the planning save of {story}
///
/// The oldest save of the story still queued is being written now, and the planner announces the board.
Future<void> thePlannerStartsThePlanningSaveOf(WidgetTester tester, String story) async {
  World.planning.startSave(World.planning.queuedSaveOf(story));
  await World.settle(tester);
}
