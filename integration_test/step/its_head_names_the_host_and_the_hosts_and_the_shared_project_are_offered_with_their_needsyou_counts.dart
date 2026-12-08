import 'package:flutter_test/flutter_test.dart';

import 'package:flutter/widgets.dart';

import '../support/e2e.dart';
import '../support/each_machine.dart';

/// Usage: its head names the host and the host's and the shared project are offered with their needs-you counts
Future<void> itsHeadNamesTheHostAndTheHostsAndTheSharedProjectAreOfferedWithTheirNeedsyouCounts(WidgetTester tester) =>
    eachStep(
      tester,
      5,
      "its head names the host and the host's and the shared project are offered with their needs-you counts",
      picture: true,
      () async {
        await reachThePlanningOf(tester, EachMachine.host);
        await reachTheBoard(tester);
        expect(find.byKey(const ValueKey<String>('planning-planner-unknown')), findsNothing);
        await untilTheProjectsAreRead(tester);
        await tester.tap(find.byKey(const ValueKey<String>('planning-project')));
        await pumpFor(tester);
        for (final project in [EachMachine.hostProject, EachMachine.sharedProject]) {
          await pumpUntil(
            tester,
            () => find.byKey(ValueKey<String>('planning-project-item-count $project')).evaluate().isNotEmpty,
            what: "the needs-you count of $project in the switcher",
          );
        }
        expect(find.byKey(ValueKey<String>('planning-project-item ${EachMachine.laptopProject}')), findsNothing);
        await keepTheSwitcherClosed(tester);
      },
    );
