import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: fixing it in a terminal is not offered
Future<void> fixingItInATerminalIsNotOffered(WidgetTester tester) async {
  await World.toStartStep(tester, StartPage.task);
  expect(find.byKey(const Key('start-agent')), findsOneWidget, reason: 'the step that would offer it');
  expect(find.byKey(const Key('start-fix-in-a-terminal')), findsNothing);
}
