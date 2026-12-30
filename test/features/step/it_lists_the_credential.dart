import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: it lists the credential {'a-provider'}
Future<void> itListsTheCredential(WidgetTester tester, String name) async {
  expect(find.byKey(const Key('credential-name')), findsWidgets);
  expect(find.text(name), findsOneWidget);
}
