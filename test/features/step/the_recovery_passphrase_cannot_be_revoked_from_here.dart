import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: the recovery passphrase cannot be revoked from here
Future<void> theRecoveryPassphraseCannotBeRevokedFromHere(WidgetTester tester) async {
  expect(find.byKey(const Key('keyslot slot-0')), findsOneWidget);
  expect(find.byKey(const Key('revoke slot-0')), findsNothing);
}
