import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: ten minutes pass while the planner waits for the tracker
Future<void> tenMinutesPassWhileThePlannerWaitsForTheTracker(WidgetTester tester) async {
  // Past the board's own wait for an unanswered save (five minutes) and any resend timer, on the test's clock: a
  // tracker's limit can last longer, and a board that then tells the person to move the card again makes the planner's
  // save and the person's second one both land.
  await tester.pump(const Duration(minutes: 10));
  await World.settle(tester);
}
