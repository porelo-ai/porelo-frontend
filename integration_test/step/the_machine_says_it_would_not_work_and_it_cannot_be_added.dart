import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/remote.dart';

/// Usage: the machine says it would not work, and it cannot be added
Future<void> theMachineSaysItWouldNotWorkAndItCannotBeAdded(WidgetTester tester) async {
  debugPrint('the check said: $theCheckSaid');
  expect(
    find.text('This cannot be added yet.'),
    findsOneWidget,
    reason: 'the real dry run let through what a declare would refuse',
  );
  expect(theCheckSaid, isNotEmpty, reason: 'the refusal says nothing a person could act on');
  expect(
    tester.widget<ButtonStyleButton>(find.byKey(const Key('connection-add'))).onPressed,
    isNull,
    reason: 'Add it is pressable over a refusal',
  );
}
