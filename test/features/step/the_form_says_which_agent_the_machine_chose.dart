import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: the form says which agent the machine chose
Future<void> theFormSaysWhichAgentTheMachineChose(WidgetTester tester) async {
  await World.toStartStep(tester, StartPage.task);
  expect(find.byKey(const Key('start-machine-chose')), findsOneWidget);
}
