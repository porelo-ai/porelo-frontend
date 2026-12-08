import 'package:flutter_test/flutter_test.dart';

import '../support/each_machine.dart';

/// Usage: the three readers start
///
/// The driver's probe of the host after the approvals: the plan's tasks running there besides the authors, one reader
/// per work repository, all started with no new order.
Future<void> theThreeReadersStart(WidgetTester tester) => eachStep(tester, 13, 'the three readers start', () async {
  await askTheDriver('probe-readers', patience: const Duration(minutes: 12));
  final seen = theDriversProbe('readers');
  final authors = EachMachine.found['authors']!.split(' ');
  final readers = (seen['running'] as List).cast<String>().where((each) => !authors.contains(each));
  expect(readers, hasLength(3), reason: 'not three readers running after the approval: $seen');
});
