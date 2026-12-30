import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the planner was asked for the assistant with the agent {'other-agent'}
Future<void> thePlannerWasAskedForTheAssistantWithTheAgent(WidgetTester tester, String agent) async {
  expect(World.planning.assistantsAsked.single, (agent: agent, model: 'chosen-model'));
}
