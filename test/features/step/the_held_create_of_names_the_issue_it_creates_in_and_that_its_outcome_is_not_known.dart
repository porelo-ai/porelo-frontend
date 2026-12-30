import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/held_saves.dart';

/// Usage: the held create of {'Round the cart total'} names the issue it creates in {'payments-api'} and that its outcome is not known
///
/// The words are the planning screen's own; the save changes no field, and is never said to change nothing.
Future<void> theHeldCreateOfNamesTheIssueItCreatesInAndThatItsOutcomeIsNotKnown(
  WidgetTester tester,
  String title,
  String repository,
) async {
  final save = heldSaveId(title);
  final command = '$save/0';
  expect(tester.widget<Text>(find.byKey(Key('held-save-title $save'))).data, 'New issue: $title');
  expect(
    tester.widget<Text>(find.byKey(Key('held-save-creates $command'))).data,
    'Creates the issue "$title" in $repository.',
  );
  expect(
    tester.widget<Text>(find.byKey(Key('held-save-creates-unknown $command'))).data,
    'Whether the last try created it is not known.',
  );
  expect(find.textContaining('It changes no field the board names'), findsNothing);
}
