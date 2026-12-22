import '../../support/planned_orders.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';

import '../../support/said.dart';
import '../support/planning.dart';
import '../support/world.dart';

/// Usage: the planner started task {name} of {story} whose issue needs you for {'SAVE_REFUSED'}
Future<void> thePlannerStartedTaskOfWhoseIssueNeedsYouFor(
  WidgetTester tester,
  String name,
  String story,
  String reason,
) async {
  // The planner names the task as the project does, at work; this machine names it by the container Start made.
  final container = 'porelo-checkout_$name';
  final board = planningFixture();
  final reported = planningMaps(board, 'stories').singleWhere((each) => each['id'] == story);
  final issue = (reported['issues'] as List<dynamic>).first as Map<String, dynamic>;
  World.planning.giveIssueWork('checkout', issue['id'] as String, {'needsYou': true});
  World.planning.giveStoryWork('checkout', story, {
    'run': '00000000-0000-4000-9000-0000000000ab',
    'atWork': true,
    'tasks': [
      {
        'task': name,
        'containerId': container,
        'repository': 'porelo',
        'issues': [issue['id']],
        'state': 'In analysis',
        'done': 'Analyzed',
        'mode': 'UNATTENDED',
        'agent': 'Agent',
        'model': 'Model',
        'role': authorRole,
        'readLanded': <String>[],
        'since': 'instant',
        'atWork': true,
        'ended': null,
      },
    ],
    'issues': [
      {'issue': issue['id'], 'reason': reason, 'needsYou': true, 'rounds': 0, 'roundsMost': 2},
    ],
  });
  World.backend.bringsUp(
    Task.from(said(contract.Task.fromJson, {'name': container, 'task': name, 'project': 'checkout', 'running': true})),
  );
  await pushPlanning(tester, board);
}
