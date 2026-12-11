import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the planner queues planning moves
///
/// Each save the window sends waits in the planner, answered as queued, until a step starts or ends it.
Future<void> thePlannerQueuesPlanningMoves(WidgetTester tester) async {
  World.planning.queueMoves = true;
}
