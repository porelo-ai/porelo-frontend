import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_planning/src/planning.dart';

import '../support/held_saves.dart';

/// Usage: the planning board shows no held save of {story}
Future<void> thePlanningBoardShowsNoHeldSaveOf(WidgetTester tester, String story) async {
  expect(find.byType(PlanningScreen), findsOneWidget);
  // A held move kept on the board once it was resent or dropped makes this fail.
  expect(find.byKey(Key('held-save ${heldSaveId(story)}')), findsNothing);
}
