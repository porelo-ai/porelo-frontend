import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: the name is refused saying {'cannot hold a space'}
Future<void> theNameIsRefusedSaying(WidgetTester tester, String words) async {
  await World.toStartStep(tester, StartPage.task);
  expect(
    find.descendant(of: find.byKey(const Key('start-name')), matching: find.textContaining(words)),
    findsOneWidget,
  );
}
