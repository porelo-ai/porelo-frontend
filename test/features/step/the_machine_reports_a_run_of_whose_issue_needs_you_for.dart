import 'package:flutter_test/flutter_test.dart';

import '../support/planning.dart';
import '../support/world.dart';

/// Usage: the machine reports a run of {story} whose issue needs you for {'SAVE_REFUSED'}
Future<void> theMachineReportsARunOfWhoseIssueNeedsYouFor(WidgetTester tester, String story, String reason) async {
  final board = planningFixture();
  final reported = planningMaps(board, 'stories').singleWhere((each) => each['id'] == story);
  final issue = (reported['issues'] as List<dynamic>).first as Map<String, dynamic>;
  World.planning.giveIssueWork('checkout', issue['id'] as String, {'needsYou': true});
  World.planning.giveStoryWork('checkout', story, {
    'run': '00000000-0000-4000-9000-0000000000aa',
    'atWork': false,
    'tasks': <Map<String, dynamic>>[],
    'issues': [
      {'issue': issue['id'], 'reason': reason, 'needsYou': true, 'rounds': 0, 'roundsMost': 2},
    ],
  });
  await pushPlanning(tester, board);
}
