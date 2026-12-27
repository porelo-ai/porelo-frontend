import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/e2e.dart';
import '../support/new_person.dart';

/// Usage: the vault is open
Future<void> theVaultIsOpen(WidgetTester tester) async {
  if (!walkingAsANewPerson) return;
  await pumpFor(tester, const Duration(seconds: 2));
  final vault = find.byKey(const Key('machine-figure credentials'));
  noteTheWindow(tester, 'after the store');
  // The machine's answer, asked again once the terminal was put away.
  expect(find.descendant(of: vault, matching: find.text('Open')), findsOneWidget);
}
