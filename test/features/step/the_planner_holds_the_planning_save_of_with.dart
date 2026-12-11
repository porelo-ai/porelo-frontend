import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the planner holds the planning save of {story} with {'The forge did not answer the save.'}
///
/// The oldest save of the story still queued ends held for that reason, kept to be resent or dropped, and the planner
/// announces the board, whether a window shows it or not.
Future<void> thePlannerHoldsThePlanningSaveOfWith(WidgetTester tester, String story, String reason) async {
  World.planning.endSaveHeld(World.planning.queuedSaveOf(story), reason);
  await World.settle(tester);
}
