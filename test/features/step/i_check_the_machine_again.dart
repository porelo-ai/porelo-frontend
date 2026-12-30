import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// How often the machine had been asked when the check was pressed again.
int askedBeforeTheCheck = 0;

/// Usage: I check the machine again
Future<void> iCheckTheMachineAgain(WidgetTester tester) async {
  askedBeforeTheCheck = World.backend.healthAsked;
  await tester.tap(find.byKey(const Key('check-again')));
  await World.settle(tester);
}
