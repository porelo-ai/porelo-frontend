import 'package:flutter_test/flutter_test.dart';

import '../support/e2e.dart';
import '../support/each_machine.dart';

/// Usage: each watched machine has Planning with Board and Open work, and none stands at the top
Future<void> eachWatchedMachineHasPlanningWithBoardAndOpenWorkAndNoneStandsAtTheTop(WidgetTester tester) => eachStep(
  tester,
  1,
  'each watched machine has Planning with Board and Open work, and none stands at the top',
  () async {
    for (final machine in [EachMachine.laptop, EachMachine.host, EachMachine.third]) {
      await unfoldTheMachine(tester, machine);
      await pumpUntil(
        tester,
        () => [null, 'board', 'openWork'].every((view) => planningRowOf(machine, view: view).evaluate().isNotEmpty),
        what: 'Planning, Board and Open work under $machine',
        timeout: const Duration(minutes: 2),
      );
    }
    expect(planningRowsOf(null), findsNothing, reason: 'Planning stands at the top of the rail');
  },
);
