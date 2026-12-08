import 'package:flutter_test/flutter_test.dart';

import 'package:flutter/widgets.dart';

import '../support/e2e.dart';
import '../support/each_machine.dart';

/// Usage: the kept place of the host's project is open and its board shows the work done without the window
Future<void> theKeptPlaceOfTheHostsProjectIsOpenAndItsBoardShowsTheWorkDoneWithoutTheWindow(WidgetTester tester) =>
    eachStep(
      tester,
      11,
      "the kept place of the host's project is open and its board shows the work done without the window",
      () async {
        await untilThePlanningHeadNames(tester, EachMachine.host);
        // The page names the machine before the planner's projects are read: the kept project shows once they are.
        await untilTheProjectsAreRead(tester);
        final kept = find.descendant(
          of: find.byKey(const ValueKey<String>('planning-project')),
          matching: find.textContaining(EachMachine.hostProject),
        );
        await pumpUntil(tester, () => kept.evaluate().isNotEmpty, what: 'the kept project ${EachMachine.hostProject}');
        final story = theStoryOf(EachMachine.hostProject);
        await pumpUntil(
          tester,
          () =>
              theStoryWorks(story) ||
              find.byKey(ValueKey<String>('planning-card-badge $story review')).evaluate().isNotEmpty,
          what: 'the work done without the window on $story',
          timeout: const Duration(minutes: 2),
        );
      },
    );
