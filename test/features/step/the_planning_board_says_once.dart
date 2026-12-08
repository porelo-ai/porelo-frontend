import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Usage: the planning board says once {words}
///
/// Said once in the board's top, where the planning screen says what came of an action.
Future<void> thePlanningBoardSaysOnce(WidgetTester tester, String words) async {
  expect(
    find.descendant(of: find.byKey(const Key('planning-board-top')), matching: find.textContaining(words)),
    findsOneWidget,
  );
}
