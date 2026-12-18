import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/e2e.dart';

/// Usage: I grant {'e2e-grant'} from the interface
Future<void> iGrantFromTheInterface(WidgetTester tester, String entry) async {
  await switchTo(tester, E2e.name);
  await chooseInTheFinder(tester, 'Show the vault');
  final grant = find.byKey(ValueKey<String>('grant $entry'));
  await pumpUntil(
    tester,
    () => grant.evaluate().isNotEmpty,
    timeout: const Duration(seconds: 30),
    what: 'the store listing $entry to grant',
  );
  await tester.ensureVisible(grant);
  await tester.tap(grant);
  await pumpUntilShown(tester, const Key('grant-dialog'));
}
