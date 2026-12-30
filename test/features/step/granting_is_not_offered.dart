import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: granting {'a-provider'} is not offered
Future<void> grantingIsNotOffered(WidgetTester tester, String name) async {
  expect(find.byKey(ValueKey<String>('credential-row $name')), findsOneWidget);
  expect(find.byKey(ValueKey<String>('acts $name')), findsNothing);
}
