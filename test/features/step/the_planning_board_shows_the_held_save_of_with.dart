import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/held_saves.dart';
import 'the_planning_board_shows_the_held_save_of.dart';

/// Usage: the planning board shows the held save of {story} with {'The forge did not answer the save.'}
///
/// The card stands in the board's held saves; its full reason is read under its Details, opened as the person opens
/// them.
Future<void> thePlanningBoardShowsTheHeldSaveOfWith(WidgetTester tester, String story, String reason) async {
  await thePlanningBoardShowsTheHeldSaveOf(tester, story);
  final id = heldSaveId(story);
  if (find.byKey(Key('held-save-details $id')).evaluate().isEmpty) await openHeldSave(tester, story);
  final why = find.byKey(Key('held-save-why $id'));
  expect(why, findsOneWidget);
  // A held move shown without the planner's words makes this fail.
  expect(tester.widget<Text>(why).data, contains(reason));
}
