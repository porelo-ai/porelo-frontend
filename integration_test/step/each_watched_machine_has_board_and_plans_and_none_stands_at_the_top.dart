import 'package:flutter_test/flutter_test.dart';

import '../support/e2e.dart';
import '../support/each_machine.dart';

/// Usage: each watched machine has Board and Plans, and none stands at the top
Future<void> eachWatchedMachineHasBoardAndPlansAndNoneStandsAtTheTop(WidgetTester tester) =>
    eachStep(tester, 1, 'each watched machine has Board and Plans, and none stands at the top', () async {
      for (final machine in [EachMachine.laptop, EachMachine.host, EachMachine.third]) {
        await unfoldTheMachine(tester, machine);
        await pumpUntil(
          tester,
          () => ['board', 'plans'].every((block) => blockRowOf(machine, block).evaluate().isNotEmpty),
          what: 'Board and Plans under $machine',
          timeout: const Duration(minutes: 2),
        );
      }
      for (final block in ['board', 'plans']) {
        expect(blockRowOf(null, block), findsNothing, reason: 'the row of $block stands at the top of the rail');
      }
    });
