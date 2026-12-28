import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: I start the review with the agent {'an-agent'}
Future<void> iStartTheReviewWithTheAgent(WidgetTester tester, String agent) async {
  await World.toStartStep(tester, StartPage.task);
  await World.tapInView(tester, 'start-agent');
  await World.tapInView(tester, 'start-agent-choice $agent');
  await World.pressStart(tester);
}
