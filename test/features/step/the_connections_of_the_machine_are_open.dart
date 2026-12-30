import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: the connections of the machine are open
Future<void> theConnectionsOfTheMachineAreOpen(WidgetTester tester) async {
  expect(find.byKey(const Key('vault-block')), findsOneWidget);
  expect(find.byKey(const Key('add-connection')), findsOneWidget);
}
