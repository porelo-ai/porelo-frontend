import 'package:flutter_test/flutter_test.dart';

import '../support/each_machine.dart';

/// Usage: I release a plan of the host's project
Future<void> iReleaseAPlanOfTheHostsProject(WidgetTester tester) =>
    eachStep(tester, 6, "I release a plan of the host's project", () async {
      await reachThePlanningOf(tester, EachMachine.host);
      await reachTheProject(tester, EachMachine.hostProject);
      EachMachine.found['until'] = await orderTheWork(tester, EachMachine.hostProject);
      // Line 7 reads what this release certified, and certifies itself only in a window that did not release.
      EachMachine.releasedHere = true;
    });
