import 'package:flutter_test/flutter_test.dart';

import 'package:flutter/widgets.dart';

import '../support/e2e.dart';
import '../support/each_machine.dart';

/// Usage: I press Start work and close the window while the laptop stops
///
/// The release's order is Start work's: the planner starts the plan's tasks itself once its keys stand. Once the story
/// works, the driver is asked to stop the laptop, which closes the window; this run of the walk ends here.
Future<void> iPressStartWorkAndCloseTheWindowWhileTheLaptopStops(WidgetTester tester) =>
    eachStep(tester, 8, 'I press Start work and close the window while the laptop stops', () async {
      final story = theStoryOf(EachMachine.hostProject);
      // Back from the story's work to the board, whose card says the story works.
      final board = find.byKey(const ValueKey<String>('planning-crumb 0'));
      if (board.evaluate().isNotEmpty) {
        await tester.tap(board.first);
        await pumpFor(tester);
      }
      await pumpUntil(
        tester,
        () => theStoryWorks(story),
        what: 'the story $story working',
        timeout: const Duration(minutes: 10),
      );
      await askTheDriver('stop-laptop', waits: false);
    });
