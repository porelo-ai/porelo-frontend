import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: the wizard shows the line {'signed: true'} and asks nothing yet
Future<void> theWizardShowsTheLineAndAsksNothingYet(WidgetTester tester, String line) async {
  expect(find.textContaining(line), findsOneWidget);
  expect(find.byKey(const Key('assistant-words')), findsNothing);
  expect(tester.widget<ButtonStyleButton>(find.byKey(const Key('wizard-next'))).onPressed, isNull);
}
