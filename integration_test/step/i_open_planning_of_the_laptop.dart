import 'package:flutter_test/flutter_test.dart';

import '../support/each_machine.dart';

/// Usage: I open Planning of the laptop
Future<void> iOpenPlanningOfTheLaptop(WidgetTester tester) =>
    eachStep(tester, 2, 'I open Planning of the laptop', () => openPlanningOf(tester, EachMachine.laptop));
