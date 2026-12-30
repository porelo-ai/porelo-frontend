import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: the row of the subtree {'vendor/lib'} does not say {'squashed'}
Future<void> theRowOfTheSubtreeDoesNotSay(WidgetTester tester, String directory, String words) async {
  final row = find.byKey(ValueKey<String>('subtree $directory'));
  expect(row, findsOneWidget);
  expect(find.descendant(of: row, matching: find.textContaining(words)), findsNothing);
}
