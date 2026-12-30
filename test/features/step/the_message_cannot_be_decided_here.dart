import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: the message cannot be decided here
Future<void> theMessageCannotBeDecidedHere(WidgetTester tester) async {
  expect(find.byKey(const Key('release-message')), findsNothing);
  expect(find.byKey(const Key('refuse-message')), findsNothing);
}
