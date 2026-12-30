import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: merging the change {'plan'} is not offered yet
Future<void> mergingTheChangeIsNotOfferedYet(WidgetTester tester, String name) async {
  expect(tester.widget<TextButton>(find.byKey(ValueKey<String>('merge-change $name'))).onPressed, isNull);
}
