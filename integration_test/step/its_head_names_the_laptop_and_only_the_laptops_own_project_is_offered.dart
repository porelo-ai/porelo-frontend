import 'package:flutter_test/flutter_test.dart';

import '../support/each_machine.dart';

/// Usage: its head names the laptop and only the laptop's own project is offered
Future<void> itsHeadNamesTheLaptopAndOnlyTheLaptopsOwnProjectIsOffered(WidgetTester tester) => eachStep(
  tester,
  3,
  "its head names the laptop and only the laptop's own project is offered",
  picture: true,
  () async {
    await reachThePlanningOf(tester, EachMachine.laptop);
    await reachTheBoard(tester);
    // Default is the project every machine has, so each machine's planner offers it beside its own; neither the host's
    // project nor the shared one stands here.
    expect(await theProjectsOffered(tester), {EachMachine.laptopProject, 'default'});
  },
);
