import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Usage: I can go on
Future<void> iCanGoOn(WidgetTester tester) async {
  expect(tester.widget<ButtonStyleButton>(find.byKey(const Key('wizard-next'))).onPressed, isNotNull);
}
