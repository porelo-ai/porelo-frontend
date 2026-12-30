import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: the window asks whether to close anyway
Future<void> theWindowAsksWhetherToCloseAnyway(WidgetTester tester) async {
  expect(find.byKey(const Key('block-leave-anyway')), findsOneWidget);
  expect(find.text('Close the window?'), findsOneWidget);
}
