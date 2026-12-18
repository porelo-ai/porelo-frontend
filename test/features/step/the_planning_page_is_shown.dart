import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_planning/src/board.dart' show BoardPages;

import '../support/planning.dart';

/// Usage: the planning page is shown
Future<void> thePlanningPageIsShown(WidgetTester tester) async {
  // Navigating away despite canceling the question makes this fail.
  expect(find.byType(BoardPages), findsOneWidget);
  expect(planningElement('board-info'), findsOneWidget);
}
