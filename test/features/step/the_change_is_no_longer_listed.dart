import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: the change {'plan'} is no longer listed
Future<void> theChangeIsNoLongerListed(WidgetTester tester, String name) async {
  expect(find.byKey(ValueKey<String>('change $name')), findsNothing);
}
