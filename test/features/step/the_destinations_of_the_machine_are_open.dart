import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: the destinations of the machine are open
Future<void> theDestinationsOfTheMachineAreOpen(WidgetTester tester) async {
  expect(find.byKey(const Key('destinations-dialog')), findsOneWidget);
}
