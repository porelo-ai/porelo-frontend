import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: I search the work for {'billing'}
Future<void> iSearchTheWorkFor(WidgetTester tester, String words) async {
  final field = find.byKey(const ValueKey<String>('work-list-filter'));
  expect(field, findsOneWidget);
  await tester.enterText(field, words);
  await World.settle(tester);
}
