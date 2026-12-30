import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: I give it the entry {'a-provider'} for {'weather'}
Future<void> iGiveItTheEntryFor(WidgetTester tester, String entry, String destination) async {
  await World.addACredential(tester);
  await World.choose(tester, 'start-credential', 'start-credential $entry');
  final field = find.byKey(const Key('start-credential-for'));
  await tester.ensureVisible(field);
  await tester.tap(field);
  await World.settle(tester);
  // Matched loosely: a place is listed with its name beside what it is called.
  await tester.tap(find.textContaining(destination).last);
  await World.settle(tester);
}
