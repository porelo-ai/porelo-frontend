import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/src/ui/panes.dart';

/// Usage: the repository {'libs/core'} of the open work says {'Waits for review'}
Future<void> theRepositoryOfTheOpenWorkSays(WidgetTester tester, String directory, String words) async {
  final row = find.byWidgetPredicate((widget) {
    final key = widget.key;
    return key is ValueKey<String> && key.value.startsWith('task-source ') && key.value.endsWith(' $directory');
  });
  if (row.evaluate().isEmpty) {
    final page = find.descendant(of: find.byType(WorkDetail), matching: find.byType(Scrollable));
    await tester.scrollUntilVisible(row, 200, scrollable: page.first, maxScrolls: 20);
  }
  expect(find.descendant(of: row, matching: find.textContaining(words)), findsOneWidget);
}
