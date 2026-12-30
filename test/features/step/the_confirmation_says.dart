import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: the confirmation says {'exists nowhere else'}
Future<void> theConfirmationSays(WidgetTester tester, String words) async {
  expect(find.descendant(of: find.byType(AlertDialog), matching: find.textContaining(words)), findsOneWidget);
}
