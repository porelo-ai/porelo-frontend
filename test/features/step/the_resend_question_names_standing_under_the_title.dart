import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: the resend question names {'payments-api#12'} standing under the title {'Round the cart total'}
Future<void> theResendQuestionNamesStandingUnderTheTitle(WidgetTester tester, String standing, String title) async {
  final line = find.byKey(Key('held-save-resend-standing $standing'));
  expect(line, findsOneWidget);
  expect(tester.widget<Text>(line).data, 'Already standing under this title: $standing $title');
}
