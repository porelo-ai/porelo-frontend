import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: the shell of the trial is not offered
Future<void> theShellOfTheTrialIsNotOffered(WidgetTester tester) async {
  expect(find.byKey(const Key('review-trial-shell')), findsNothing);
  expect(find.byKey(const Key('review-trial-end')), findsOneWidget);
}
