import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: opening it with this device is not offered
Future<void> openingItWithThisDeviceIsNotOffered(WidgetTester tester) async {
  await World.toStartStep(tester, StartPage.task);
  // A device that is not enrolled has nothing to open it with, so nothing is offered for it.
  expect(find.byKey(const Key('start-agent')), findsOneWidget, reason: 'the step that would offer it');
  expect(find.byKey(const Key('open-with-this-device')), findsNothing);
}
