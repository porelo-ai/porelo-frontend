import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/held_saves.dart';

/// Usage: the held save of {'cart-move'} says it would move {'cart-move'} back
///
/// Its card says, of the issue it changes, from where to where resending would move it.
Future<void> theHeldSaveOfSaysItWouldMoveBack(WidgetTester tester, String story, String target) async {
  final said = find.byKey(Key('held-save-moves-back ${heldSaveId(story)} $target'));
  expect(said, findsOneWidget);
  expect(tester.widget<Text>(said).data, contains('Resending would move $target back from In review to In analysis'));
}
