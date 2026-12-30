import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/planning.dart';
import '../support/world.dart';

/// Usage: planning warns that moving {id} stops its running work
Future<void> planningWarnsThatMovingStopsItsRunningWork(WidgetTester tester, String id) async {
  // Saving a move over running work without asking, or not saying the tasks stop, makes this fail.
  expect(planningElement('move-warning'), findsOneWidget);
  final said = planningText(tester, find.byKey(Key('planning-move-stops $id')));
  const opening = 'has agent tasks at work, stopped first: ';
  expect(said, contains(opening));
  final named = said.split(opening).last.replaceFirst(RegExp(r'\.$'), '').split(', ');
  final atWork = World.planning.containersAtWork('checkout', id);
  // Leaving out a task that would be stopped, or naming one that does not run, makes this fail.
  expect(named, unorderedEquals(atWork.keys));
  World.planning.shownToStop = {for (final task in named) atWork[task]!};
  expect(
    find.descendant(of: planningElement('move-confirm'), matching: find.text('Stop the tasks and move')),
    findsOneWidget,
  );
}
