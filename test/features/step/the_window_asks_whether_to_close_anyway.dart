import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Usage: the window asks whether to close anyway
Future<void> theWindowAsksWhetherToCloseAnyway(WidgetTester tester) async {
  expect(find.byKey(const Key('block-leave-anyway')), findsOneWidget);
  expect(find.text('Close the window?'), findsOneWidget);
}
