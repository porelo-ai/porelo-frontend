import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_planning/src/planning.dart';

import '../support/held_saves.dart';

/// Usage: the planning board shows the held save of {story}
Future<void> thePlanningBoardShowsTheHeldSaveOf(WidgetTester tester, String story) async {
  // A board that shows a held move only in Needs you, forgets it once left, or takes it for saved makes this fail.
  expect(
    find.descendant(of: find.byType(PlanningScreen), matching: find.byKey(Key('held-save ${heldSaveId(story)}'))),
    findsOneWidget,
  );
}
