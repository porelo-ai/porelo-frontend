import 'package:flutter_test/flutter_test.dart';

/// Usage: the start is on step {'The task'}
Future<void> theStartIsOnStep(WidgetTester tester, String title) async {
  expect(find.textContaining(RegExp('^Step [1-4] of 4 — $title\$')), findsOneWidget);
}
