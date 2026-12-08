import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the planner was asked to discuss the idea with the agent {'other-agent'}
Future<void> thePlannerWasAskedToDiscussTheIdeaWithTheAgent(WidgetTester tester, String agent) async {
  final asked = World.planning.discussionsAsked.single;
  expect(asked.agent, agent);
}
