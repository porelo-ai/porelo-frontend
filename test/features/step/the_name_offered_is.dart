import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: the name offered is {'payments-api'}
Future<void> theNameOfferedIs(WidgetTester tester, String name) async {
  await World.toStartStep(tester, StartPage.task);
  expect(tester.widget<TextField>(find.byKey(const Key('start-name'))).controller!.text, name);
}
