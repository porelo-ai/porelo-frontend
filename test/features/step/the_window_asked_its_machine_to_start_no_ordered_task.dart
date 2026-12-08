import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the window asked its machine to start no ordered task
Future<void> theWindowAskedItsMachineToStartNoOrderedTask(WidgetTester tester) async {
  await World.settle(tester);
  // The planner starts its tasks and discussions itself through Porelo; a start from this window would be a second one.
  expect(World.backend.startsOrdered, isEmpty);
  expect(World.backend.discussed, isEmpty);
}
