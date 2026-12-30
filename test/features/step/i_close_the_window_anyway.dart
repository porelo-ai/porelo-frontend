import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: I close the window anyway
///
/// Answers the window's own question over a page that gave no answer, then agrees to the window's closing question
/// that follows it.
Future<void> iCloseTheWindowAnyway(WidgetTester tester) async {
  await tester.tap(
    find.descendant(of: find.byKey(const Key('block-leave-anyway')), matching: find.text('Close anyway')),
  );
  await World.settle(tester);
  await tester.tap(find.widgetWithText(FilledButton, 'Close it'));
  await World.settle(tester);
}
