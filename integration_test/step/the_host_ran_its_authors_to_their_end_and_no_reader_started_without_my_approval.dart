import 'package:flutter_test/flutter_test.dart';

import '../support/each_machine.dart';

/// Usage: the host ran its authors to their end and no reader started without my approval
///
/// Read from the driver's probe of the host while the laptop was stopped: the plan's authors, one per work repository,
/// each seen running and then ended (`porelo task status --json`), and every other task of the plan, of which none ran
/// in the minutes after: each author's work lands only when the person approves it at the gate, and the readers follow
/// the landings.
Future<void> theHostRanItsAuthorsToTheirEndAndNoReaderStartedWithoutMyApproval(
  WidgetTester tester,
) => eachStep(tester, 9, 'the host ran its authors to their end and no reader started without my approval', () async {
  final seen = theDriversProbe('without-window');
  final authors = (seen['authors'] as List).cast<String>();
  expect(authors, hasLength(3), reason: 'not three authors seen running: $seen');
  expect((seen['authorsEnded'] as List).toSet(), authors.toSet(), reason: 'not every author was seen ended: $seen');
  expect(seen['othersRan'], isEmpty, reason: 'a task started before the approval: $seen');
  expect(seen['quietMinutes'], greaterThanOrEqualTo(3), reason: 'the host was not watched long after the ends: $seen');
  // A look every 15 seconds besides the call's own time: three quiet minutes are at least six answered looks, one in
  // each half minute, not time alone.
  expect(seen['quietLooks'], greaterThanOrEqualTo(6), reason: 'the host did not answer in the quiet minutes: $seen');
  expect(seen['laptopStopped'], isTrue, reason: 'the laptop still answered after its stop: $seen');
  EachMachine.found['authors'] = authors.join(' ');
});
