import 'package:flutter_test/flutter_test.dart';

import 'package:flutter/widgets.dart';

import '../support/e2e.dart';
import '../support/each_machine.dart';

/// Usage: the host's page and Needs you say it restarted, the host is marked Restarted, and Start work starts nothing
Future<void> theHostsPageAndNeedsYouSayItRestartedTheHostIsMarkedRestartedAndStartWorkStartsNothing(
  WidgetTester tester,
) => eachStep(
  tester,
  15,
  "the host's page and Needs you say it restarted, the host is marked Restarted, and Start work starts nothing",
  picture: true,
  () async {
    final host = EachMachine.host;
    await toTheMachines(tester);
    await pumpUntil(
      tester,
      () => isMarkedRestarted(host),
      what: '$host marked Restarted',
      timeout: const Duration(minutes: 3),
    );
    for (final block in ['board', 'plans']) {
      expect(
        find.descendant(of: blockRowOf(host, block), matching: find.text('Restarted')),
        findsNothing,
        reason: 'the row of $block carries the mark of its machine',
      );
    }
    await tester.tap(machineEntry(host).first);
    await pumpFor(tester);
    await pumpUntilShown(tester, const Key('host-restarted-says'));
    final says = tester.widget<Text>(find.byKey(const Key('host-restarted-says'))).data ?? '';
    expect(says, contains(host));
    await toThePlace(tester, 'attention');
    await pumpUntil(tester, () => find.textContaining(says).evaluate().isNotEmpty, what: 'the same words in Needs you');
    await reachThePlanningOf(tester, host);
    await reachTheProject(tester, EachMachine.hostProject);
    await orderTheWork(tester, EachMachine.hostProject);
    await askTheDriver('probe-held');
    final held = theDriversProbe('held');
    expect(held['running'], isEmpty, reason: 'the host started work while its starts are held: $held');
  },
);
