import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Usage: the wizard says the refusal {'Porelo has no certified key left for this start.'}
Future<void> theWizardSaysTheRefusal(WidgetTester tester, String words) async {
  expect(tester.widget<Text>(find.byKey(const Key('assistant-refused'))).data, contains(words));
}
