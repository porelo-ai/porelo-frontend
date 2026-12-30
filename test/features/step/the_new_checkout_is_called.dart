import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: the new checkout is called {'api-web'}
Future<void> theNewCheckoutIsCalled(WidgetTester tester, String name) async {
  final field = tester.widget<TextField>(find.byKey(const Key('start-checkout-name')));
  expect(field.controller!.text, name);
}
