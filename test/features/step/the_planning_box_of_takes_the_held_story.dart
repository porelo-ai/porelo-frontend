import 'package:flutter_test/flutter_test.dart';

import '../support/planning.dart';

/// Usage: the planning box of {state} takes the held story
Future<void> thePlanningBoxOfTakesTheHeldStory(WidgetTester tester, String state) async {
  expect(planningBox(state), findsOneWidget);
  expect(
    planningBoxBorders(tester, state),
    contains(2.0),
    reason: 'the box of $state does not show the held story as taken',
  );
}
