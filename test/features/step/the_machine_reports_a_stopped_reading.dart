import 'package:flutter_test/flutter_test.dart';

import '../support/planning.dart';
import '../support/world.dart';

/// Usage: the machine reports a stopped reading
Future<void> theMachineReportsAStoppedReading(WidgetTester tester) async {
  final board = planningFixture();
  final story = planningMaps(board, 'stories').singleWhere((story) => story['id'] == 'ST291');
  final issue = (story['issues'] as List<dynamic>).first as Map<String, dynamic>;
  issue['state'] = 'Reading';
  World.planning.giveIssueWork('checkout', issue['id'] as String, {
    'rounds': 3,
    'roundsMost': 4,
    'readingStopped': true,
  });
  // An issue under reading puts its open story there, as the planner derives it.
  story['state'] = 'Reading';
  await pushPlanning(tester, board);
}
