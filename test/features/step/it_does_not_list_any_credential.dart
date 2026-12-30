import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: it does not list any credential
Future<void> itDoesNotListAnyCredential(WidgetTester tester) async {
  expect(find.byKey(const Key('credential-name')), findsNothing);
}
