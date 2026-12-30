import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: I ask it to {'Fix the rounding and add a test'}
Future<void> iAskItTo(WidgetTester tester, String prompt) async {
  await World.toStartStep(tester, StartPage.task);
  await tester.enterText(find.byKey(const Key('start-prompt')), prompt);
  await World.settle(tester);
}
