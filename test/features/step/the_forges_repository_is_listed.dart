import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: the forge's repository {'acme/web'} is listed
Future<void> theForgesRepositoryIsListed(WidgetTester tester, String name) async {
  expect(find.byKey(ValueKey<String>('repository $name')), findsOneWidget);
}
