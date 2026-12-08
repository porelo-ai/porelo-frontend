import 'package:flutter_test/flutter_test.dart';

import '../support/e2e.dart';
import '../support/each_machine.dart';

/// Usage: the window runs on the laptop and watches the walk's machines
///
/// The window's machine list and their ssh files are the driver's, written before the window first started, as a
/// person had them; the window is shown and each machine reached, nothing set up.
Future<void> theWindowRunsOnTheLaptopAndWatchesTheWalksMachines(WidgetTester tester) =>
    eachStep(tester, 0, "the window runs on the laptop and watches the walk's machines", () async {
      await showTheInterface(tester);
      await toTheMachines(tester);
      for (final machine in [EachMachine.laptop, EachMachine.host, EachMachine.third]) {
        await pumpUntil(
          tester,
          () => machineEntry(machine).evaluate().isNotEmpty,
          what: 'the machine $machine in the rail',
          timeout: const Duration(minutes: 2),
        );
      }
    });
