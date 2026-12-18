import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: starting is not offered yet
Future<void> startingIsNotOfferedYet(WidgetTester tester) async {
  // As far as the dialog lets a person go: the step that holds the start, or the review.
  await World.toStartStep(tester, StartPage.review, mayBeHeld: true);
  final start = find.byKey(const Key('start-go'));
  final button = tester.widget<FilledButton>(
    start.evaluate().isNotEmpty ? start : find.byKey(const Key('wizard-next')),
  );
  expect(button.onPressed, isNull);
}
