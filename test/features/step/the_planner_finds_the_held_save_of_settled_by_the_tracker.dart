import 'package:flutter_test/flutter_test.dart';

import '../support/held_saves.dart';
import '../support/world.dart';

/// Usage: the planner finds the held save of {'cart-move'} settled by the tracker
///
/// The tracker already holds what the save would write, so the planner's next board no longer names it.
Future<void> thePlannerFindsTheHeldSaveOfSettledByTheTracker(WidgetTester tester, String story) async {
  World.planning.settleSave('checkout', heldSaveId(story));
  await World.settle(tester);
}
