import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: I open the review of the repository {'apps/web'} of the open work
Future<void> iOpenTheReviewOfTheRepositoryOfTheOpenWork(WidgetTester tester, String directory) async {
  final row = find.byWidgetPredicate((widget) {
    final key = widget.key;
    return key is ValueKey<String> && key.value.startsWith('task-source ') && key.value.endsWith(' $directory');
  });
  final open = find.descendant(of: row, matching: find.text('Open its review'));
  await tester.ensureVisible(open);
  await tester.pump();
  await tester.tap(open);
  await World.settle(tester);
}
