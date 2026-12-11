import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/planning.dart';

/// Usage: the planning box of {state} takes the held story
///
/// A box that takes the card held over it draws its border twice as wide; one that refuses it keeps its thin border.
Future<void> thePlanningBoxOfTakesTheHeldStory(WidgetTester tester, String state) async {
  final box = planningElement(state == 'Reopen' ? 'box reopen' : 'box $state');
  expect(box, findsOneWidget);
  final drawn = tester.widgetList<Container>(find.descendant(of: box, matching: find.byType(Container)));
  final widths = [
    for (final each in drawn)
      if (each.decoration case BoxDecoration(border: Border(top: final side))) side.width,
  ];
  expect(widths, contains(2.0), reason: 'the box of $state does not show the held story as taken');
}
