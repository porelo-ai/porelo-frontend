import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the planner was told nothing is gone
Future<void> thePlannerWasToldNothingIsGone(WidgetTester tester) async {
  expect(World.planningForgot, isEmpty);
}
