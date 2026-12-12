import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the planner follows only the project {'checkout'}
Future<void> thePlannerFollowsOnlyTheProject(WidgetTester tester, String project) async {
  await World.settle(tester);
  // Each open change stream has the planner load and poll its project: one listed and not shown is never followed.
  expect(World.planning.followed, {project});
  expect(World.planning.following[project], 1, reason: 'the project shown is followed by one stream');
}
