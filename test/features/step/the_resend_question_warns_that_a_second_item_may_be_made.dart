import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: the resend question warns that a second item may be made
Future<void> theResendQuestionWarnsThatASecondItemMayBeMade(WidgetTester tester) async {
  expect(find.text('Send the new item again?'), findsOneWidget);
  expect(
    tester.widget<Text>(find.byKey(const Key('held-save-resend-warning'))).data,
    'The tracker did not say whether the last try made it, so it may already stand; '
    'sending it again may make a second one.',
  );
}
