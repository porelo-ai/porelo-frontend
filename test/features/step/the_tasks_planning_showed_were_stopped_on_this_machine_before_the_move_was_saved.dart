import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the tasks planning showed were stopped on this machine before the move was saved
Future<void> theTasksPlanningShowedWereStoppedOnThisMachineBeforeTheMoveWasSaved(WidgetTester tester) async {
  final shown = World.planning.shownToStop;
  expect(shown, isNotEmpty, reason: 'the question named the tasks it stops');
  // Ending a task the question did not name, or leaving one it named running, makes this fail.
  expect(World.backend.stops, unorderedEquals(shown));
  expect(World.planning.moveCalls, hasLength(1));
  // Saving the move first and stopping its work after makes this fail.
  expect(World.planning.atWorkWhenSaved, isEmpty);
}
