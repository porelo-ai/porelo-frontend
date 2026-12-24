import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Usage: the planning drop hint names {state}
Future<void> thePlanningDropHintNames(WidgetTester tester, String state) async {
  // Removing the candidate hint from DragTarget makes this fail during a held drag.
  // The box is built whether or not its phase shows it, so the hint is read even out of view.
  final box = find.byKey(Key('planning-box $state'), skipOffstage: false);
  expect(box, findsOneWidget);
  expect(find.descendant(of: box, matching: find.text('Drop here for $state', skipOffstage: false)), findsOneWidget);
}
