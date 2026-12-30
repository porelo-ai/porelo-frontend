import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: what to ask it cannot be filled in
Future<void> whatToAskItCannotBeFilledIn(WidgetTester tester) async {
  await World.toStartStep(tester, StartPage.task);
  // The backend would accept a prompt with SHELL and record SHELL — a run nobody is attached to,
  // described as one somebody is driving. So the combination is not offered at all.
  expect(find.byKey(const Key('start-mode')), findsOneWidget);
  expect(find.byKey(const Key('start-prompt')), findsNothing);
}
