import 'package:flutter_test/flutter_test.dart';

import '../support/idea_walk.dart';

/// Usage: the planner of the run answers for the project
Future<void> thePlannerOfTheRunAnswersForTheProject(
  WidgetTester tester,
) => walked(tester, '1 read: the planner of the run answers for ${Walk.project}', () async {
  // The window follows whichever planner of the account answers: one running from elsewhere is not the one under test.
  expect(theRunsPlannerRuns(), isTrue, reason: 'a process of this account runs ${Walk.planner}');
  await probe(['health']);
  await probe(['faults']);
});
