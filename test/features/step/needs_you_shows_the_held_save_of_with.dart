import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/held_saves.dart';

/// Usage: Needs you shows the held save of {story} with {'The forge did not answer the save.'}
///
/// Held saves are shown and acted on under Needs you, never on the board; the save's full reason is read under its
/// Details, opened as the person opens them.
Future<void> needsYouShowsTheHeldSaveOfWith(WidgetTester tester, String story, String reason) async {
  final id = heldSaveId(story);
  // A held move that is not shown under Needs you, is forgotten once the person left, or reads as saved makes this
  // fail.
  expect(
    find.descendant(of: find.byKey(const Key('open-attention')), matching: find.byKey(Key('held-save $id'))),
    findsOneWidget,
  );
  if (find.byKey(Key('held-save-details $id')).evaluate().isEmpty) await openHeldSave(tester, story);
  final why = find.byKey(Key('held-save-why $id'));
  expect(why, findsOneWidget);
  // A held move shown without the planner's words makes this fail.
  expect(tester.widget<Text>(why).data, contains(reason));
}
