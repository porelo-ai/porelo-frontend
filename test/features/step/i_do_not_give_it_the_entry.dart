import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: I do not give it the entry {'a-provider'}
Future<void> iDoNotGiveItTheEntry(WidgetTester tester, String entry) async {
  await World.openMoreOptions(tester);
  final field = find.byKey(ValueKey<String>('start-credential $entry'));
  await tester.ensureVisible(field);
  await tester.tap(field);
  await World.settle(tester);
  await tester.tap(find.text('Not given').last);
  await World.settle(tester);
}
