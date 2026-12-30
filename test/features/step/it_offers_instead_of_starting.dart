import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: it offers {'Sign in first'} instead of starting
Future<void> itOffersInsteadOfStarting(WidgetTester tester, String label) async {
  await World.toStartStep(tester, StartPage.task);
  expect(tester.widget<ButtonStyleButton>(find.byKey(const Key('wizard-next'))).onPressed, isNull);
  expect(find.widgetWithText(FilledButton, label), findsOneWidget);
}
