import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Usage: the subtree {'vendor/lib'} cannot be brought current
Future<void> theSubtreeCannotBeBroughtCurrent(WidgetTester tester, String directory) async {
  expect(find.byKey(ValueKey<String>('subtree $directory')), findsOneWidget);
  expect(find.byKey(ValueKey<String>('subtree-pull $directory')), findsNothing);
}
