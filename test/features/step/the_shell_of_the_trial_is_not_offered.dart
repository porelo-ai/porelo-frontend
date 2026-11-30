import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Usage: the shell of the trial is not offered
Future<void> theShellOfTheTrialIsNotOffered(WidgetTester tester) async {
  expect(find.byKey(const Key('review-trial-shell')), findsNothing);
  expect(find.byKey(const Key('review-trial-end')), findsOneWidget);
}
