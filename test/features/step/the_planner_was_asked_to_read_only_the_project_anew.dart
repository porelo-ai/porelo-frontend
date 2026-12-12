import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the planner was asked to read only the project {'checkout'} anew
Future<void> thePlannerWasAskedToReadOnlyTheProjectAnew(WidgetTester tester, String project) async {
  await World.settle(tester);
  // A person's reload reads the project shown from its tracker; one listed and not shown is left alone.
  expect(World.planning.refreshes, [project]);
}
