import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/drafts.dart';
import '../support/world.dart';

/// Usage: I click the draft {1}
///
/// Clicks it and gives the copy its real time: rendering a drawing and keeping a file are no fake clock's.
Future<void> iClickTheDraft(WidgetTester tester, num number) async {
  final row = find.byKey(ValueKey<String>('draft ${number.toInt()}'));
  await toTheDrafts(tester);
  await tester.ensureVisible(row);
  await World.settle(tester);
  await tester.tap(row);
  final problem = find.byKey(ValueKey<String>('draft-problem ${number.toInt()}'));
  for (var tries = 0; tries < 50 && DraftsDesk.opened.isEmpty && problem.evaluate().isEmpty; tries++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump();
  }
  await World.settle(tester);
}
