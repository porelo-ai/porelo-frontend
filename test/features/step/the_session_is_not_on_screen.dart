import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: the session is not on screen
Future<void> theSessionIsNotOnScreen(WidgetTester tester) async {
  expect(find.byKey(const Key('terminal')), findsNothing);
}
