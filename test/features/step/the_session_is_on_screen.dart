import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: the session is on screen
Future<void> theSessionIsOnScreen(WidgetTester tester) async {
  expect(find.byKey(const Key('terminal')), findsOneWidget);
}
