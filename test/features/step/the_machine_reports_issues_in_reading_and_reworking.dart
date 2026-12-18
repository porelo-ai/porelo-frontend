import 'package:flutter_test/flutter_test.dart';

import '../support/planning.dart';
import '../support/world.dart';

/// Usage: the machine reports issues in Reading and Reworking
Future<void> theMachineReportsIssuesInReadingAndReworking(WidgetTester tester) async {
  final board = planningFixture();
  final story = planningMaps(board, 'stories').singleWhere((story) => story['id'] == 'ST291');
  final issues = (story['issues'] as List<dynamic>).cast<Map<String, dynamic>>();
  issues[0]['state'] = 'Reading';
  issues[1]['state'] = 'Reworking';
  World.planning
    ..giveIssueWork('checkout', issues[0]['id'] as String, {'rounds': 2, 'roundsMost': 5})
    ..giveIssueWork('checkout', issues[1]['id'] as String, {'rounds': 4, 'roundsMost': 7});
  // The open story stands in the furthest state its issues are built in, as the planner derives it.
  story['state'] = 'Reworking';
  await pushPlanning(tester, board);
}
