import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Usage: the machine cannot be added yet
Future<void> theMachineCannotBeAddedYet(WidgetTester tester) async {
  expect(tester.widget<FilledButton>(find.byKey(const Key('wizard-add'))).onPressed, isNull);
}
