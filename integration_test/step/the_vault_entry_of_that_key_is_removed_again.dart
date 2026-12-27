import 'package:flutter_test/flutter_test.dart';

import '../support/remote.dart';

/// Usage: the vault entry of that key is removed again
Future<void> theVaultEntryOfThatKeyIsRemovedAgain(WidgetTester tester) async {
  // The removal in the window takes the secret with the record, so nothing here deletes it.
  final entry = theVaultEntry;
  expect(entry, isNotNull, reason: 'no vault entry was recorded');
  final left = await onTheTestMachine('PATH="\$HOME/.local/bin:\$PATH"; porelo vault list --json');
  expect(namesListedAsJson(left), isNot(contains(entry)), reason: left);
}
