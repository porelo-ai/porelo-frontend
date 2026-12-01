import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the planner was told {'checkout'} is gone
Future<void> thePlannerWasToldIsGone(WidgetTester tester, String project) async {
  expect(World.planningForgot, [project]);
}
