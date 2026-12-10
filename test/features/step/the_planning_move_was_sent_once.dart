import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the planning move was sent once
Future<void> thePlanningMoveWasSentOnce(WidgetTester tester) async {
  // A window that sends the save again while the planner sends it too, so an issue is made twice, makes this fail.
  expect(World.planning.moveCalls, hasLength(1));
}
