import 'package:flutter_test/flutter_test.dart';

import '../support/held_saves.dart';
import '../support/world.dart';

/// Usage: the planner holds a save of {'cart-move'} that would move it back
///
/// A save made on the board that the planner holds, and says would set the story back from where it stands now.
Future<void> thePlannerHoldsASaveOfThatWouldMoveItBack(WidgetTester tester, String story) async {
  World.planning.holdSave('checkout', heldSaveOf(story, settledByMaker: false, movesBack: true));
  await World.settle(tester);
}
