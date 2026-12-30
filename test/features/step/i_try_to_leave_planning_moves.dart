import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: I try to leave planning moves
Future<void> iTryToLeavePlanningMoves(WidgetTester tester) async {
  // The rail is longer than the window now, so its first row can stand above what is shown.
  await tester.ensureVisible(find.byKey(const Key('rail work')));
  await tester.tap(find.byKey(const Key('rail work')));
  await World.settle(tester);
}
