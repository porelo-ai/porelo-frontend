import 'package:flutter_test/flutter_test.dart';

import '../support/e2e.dart';
import '../support/each_machine.dart';

/// Usage: the laptop and the window start again
///
/// The driver started the laptop again and this run of the walk started the window, which line 0 showed; here the
/// window is the one of a laptop that was stopped, and it reaches the host again.
Future<void> theLaptopAndTheWindowStartAgain(WidgetTester tester) =>
    eachStep(tester, 10, 'the laptop and the window start again', () async {
      final started = theDriversProbe('laptop-started');
      expect(started['bootBefore'], isNotEmpty, reason: '$started');
      expect(started['bootAfter'], isNot(started['bootBefore']), reason: 'the laptop was not started again: $started');
      await toTheMachines(tester);
      await pumpUntil(
        tester,
        () => machineEntry(EachMachine.host).evaluate().isNotEmpty,
        what: 'the host in the rail after the restart',
        timeout: const Duration(minutes: 2),
      );
    });
