import 'package:flutter_test/flutter_test.dart';

import 'package:flutter/widgets.dart';

import '../support/e2e.dart';
import '../support/each_machine.dart';

/// Usage: the notice, its Needs-you row and the mark are gone, the interrupted task runs on and the held work starts
Future<void> theNoticeItsNeedsyouRowAndTheMarkAreGoneTheInterruptedTaskRunsOnAndTheHeldWorkStarts(
  WidgetTester tester,
) => eachStep(
  tester,
  17,
  'the notice, its Needs-you row and the mark are gone, the interrupted task runs on and the held work starts',
  picture: true,
  () async {
    final host = EachMachine.host;
    await pumpUntil(
      tester,
      () => find.byKey(const Key('host-restarted')).evaluate().isEmpty,
      what: "the host's notice gone",
      timeout: const Duration(minutes: 2),
    );
    await toTheMachines(tester);
    await pumpUntil(tester, () => !isMarkedRestarted(host), what: 'the mark Restarted gone from $host');
    await toThePlace(tester, 'attention');
    expect(find.textContaining('$host restarted'), findsNothing);
    await askTheDriver('probe-after-go-on', patience: const Duration(minutes: 5));
    final interrupted = theDriversProbe('interrupted');
    expect(interrupted['running'], isTrue, reason: 'the interrupted task does not run on: $interrupted');
    expect(interrupted['afterRestart'], 'BACK', reason: '$interrupted');
    // The held work is a task the host did not know while its starts were held (line 15's probe).
    final known = (theDriversProbe('held')['known'] as List).cast<String>().toSet();
    final after = theDriversProbe('after-go-on').entries.where((each) => each.value == true).map((each) => each.key);
    expect(
      after.where((name) => !known.contains(name)),
      isNotEmpty,
      reason: 'the held work did not start: running $after, known while held $known',
    );
  },
);
