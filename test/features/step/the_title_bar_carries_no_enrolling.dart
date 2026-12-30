import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: the title bar carries no enrolling
Future<void> theTitleBarCarriesNoEnrolling(WidgetTester tester) async {
  // Beside the lock it read as a task left undone, on every machine this device is not enrolled on.
  expect(find.byKey(const Key('vault-enroll')), findsNothing);
  expect(find.text('Enroll this device'), findsNothing);
}
