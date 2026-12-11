import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: {2} planning moves were sent
///
/// Counts the save calls that reached the planner, answered or not.
Future<void> planningMovesWereSent(WidgetTester tester, int count) async {
  // Read while the planner still holds its answer to the first, a window that sends a move only after the answer to
  // the one before it makes this fail; read later, a window that sends a move twice does.
  expect(World.planning.moveCalls, hasLength(count));
}
