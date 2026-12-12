import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the planner was asked nothing about the held saves
Future<void> thePlannerWasAskedNothingAboutTheHeldSaves(WidgetTester tester) async {
  expect(World.planning.heldSaveCalls, isEmpty);
}
