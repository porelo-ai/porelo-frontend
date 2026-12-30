import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: the machine cannot be added yet
Future<void> theMachineCannotBeAddedYet(WidgetTester tester) async {
  expect(tester.widget<FilledButton>(find.byKey(const Key('wizard-add'))).onPressed, isNull);
}
