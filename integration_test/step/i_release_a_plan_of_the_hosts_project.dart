import 'package:flutter_test/flutter_test.dart';

import '../support/each_machine.dart';

/// Usage: I release a plan of the host's project
Future<void> iReleaseAPlanOfTheHostsProject(WidgetTester tester) =>
    eachStep(tester, 6, "I release a plan of the host's project", () async {
      await chooseTheProject(tester, EachMachine.hostProject);
      EachMachine.found['until'] = await orderTheWork(tester, EachMachine.hostProject);
    });
