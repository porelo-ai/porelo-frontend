import 'package:flutter_test/flutter_test.dart';

import '../support/each_machine.dart';

/// Usage: I open Planning of the host
Future<void> iOpenPlanningOfTheHost(WidgetTester tester) =>
    eachStep(tester, 4, 'I open Planning of the host', () => openPlanningOf(tester, EachMachine.host));
