import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: Resend all of {'checkout'} counts {1}
///
/// The held saves' Resend all of the project names how many saves it would send again.
Future<void> resendAllOfCounts(WidgetTester tester, String project, int count) async {
  final all = find.byKey(Key('held-saves-resend-all $project'));
  expect(all, findsOneWidget);
  expect(find.descendant(of: all, matching: find.text('Resend all ($count)')), findsOneWidget);
}
