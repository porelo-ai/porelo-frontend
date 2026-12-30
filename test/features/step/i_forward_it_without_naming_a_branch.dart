import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: I forward it without naming a branch
Future<void> iForwardItWithoutNamingABranch(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('review-forward')));
  await World.settle(tester);
  expect(find.byType(Dialog), findsNothing);
  expect(find.byType(AlertDialog), findsNothing);
}
