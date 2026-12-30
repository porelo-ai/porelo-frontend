import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/connections_menu.dart';

/// Usage: the credential {'key-github'} is not marked not protected
Future<void> theCredentialIsNotMarkedNotProtected(WidgetTester tester, String id) async {
  await openTheCredential(tester, id);
  expect(find.byKey(ValueKey<String>('details $id')), findsOneWidget);
  expect(find.byKey(ValueKey<String>('not-protected $id')), findsNothing);
}
