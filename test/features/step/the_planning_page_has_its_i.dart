import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

/// Usage: the planning page has its i
Future<void> thePlanningPageHasItsI(WidgetTester tester) async {
  final info = find.byKey(const ValueKey<String>('explanation-open block planning'));
  // On the screen, or on the window's own page where the screen is gone.
  expect(info, findsOneWidget);
}
