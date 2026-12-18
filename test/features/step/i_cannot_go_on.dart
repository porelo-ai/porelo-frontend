import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Usage: I cannot go on
Future<void> iCannotGoOn(WidgetTester tester) async {
  expect(tester.widget<ButtonStyleButton>(find.byKey(const Key('wizard-next'))).onPressed, isNull);
}
