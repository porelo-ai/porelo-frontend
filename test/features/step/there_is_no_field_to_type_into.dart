import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: there is no field to type into
Future<void> thereIsNoFieldToTypeInto(WidgetTester tester) async {
  expect(find.byType(TextField), findsNothing);
}
