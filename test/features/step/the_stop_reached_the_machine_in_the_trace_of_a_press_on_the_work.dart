import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/testing.dart';
import 'package:porelo_block/trace.dart';

import '../support/world.dart';

/// Usage: the stop reached the machine in the trace of a press on the work
Future<void> theStopReachedTheMachineInTheTraceOfAPressOnTheWork(WidgetTester tester) async {
  final kept = Trace.sink! as KeptSpans;
  // The root of a press ends once it was idle.
  await tester.pump(Trace.idle + const Duration(milliseconds: 1));
  // Here and not at the end of the test, since a trace going on holds timers.
  kept.stop();
  final asked = World.backend.stopTraces.single!;
  final root = kept.spans.singleWhere((each) => each.parent == null && each.context.traceId == asked.traceId);
  expect(root.attributes[TraceKey.page], startsWith('work'));
  expect(root.attributes[TraceKey.action], isNot(endsWith('/unknown')));
}
