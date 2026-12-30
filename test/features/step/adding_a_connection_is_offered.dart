import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: adding a connection is offered
Future<void> addingAConnectionIsOffered(WidgetTester tester) async {
  expect(tester.widget<ButtonStyleButton>(find.byKey(const Key('add-connection'))).enabled, isTrue);
}
