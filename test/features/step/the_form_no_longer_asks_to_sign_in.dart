import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: the form no longer asks to sign in
Future<void> theFormNoLongerAsksToSignIn(WidgetTester tester) async {
  await World.toStartStep(tester, StartPage.task);
  expect(find.byKey(const Key('start-sign-in')), findsNothing);
  expect(tester.widget<ButtonStyleButton>(find.byKey(const Key('wizard-next'))).onPressed, isNotNull);
}
