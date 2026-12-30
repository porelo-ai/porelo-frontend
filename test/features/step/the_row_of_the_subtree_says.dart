import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: the row of the subtree {'vendor/lib'} says {'squashed'}
Future<void> theRowOfTheSubtreeSays(WidgetTester tester, String directory, String words) async {
  expect(
    find.descendant(of: find.byKey(ValueKey<String>('subtree $directory')), matching: find.textContaining(words)),
    findsWidgets,
  );
}
