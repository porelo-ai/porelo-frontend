import 'package:flutter_test/flutter_test.dart';

import '../support/each_machine.dart';

/// Usage: I open Planning of the machine without a planner
Future<void> iOpenPlanningOfTheMachineWithoutAPlanner(WidgetTester tester) => eachStep(
  tester,
  18,
  'I open Planning of the machine without a planner',
  () => openPlanningOf(tester, EachMachine.third),
);
