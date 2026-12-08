import 'package:flutter_test/flutter_test.dart';

import '../support/planning.dart';

/// Usage: the unavailable planning source is shown
Future<void> theUnavailablePlanningSourceIsShown(WidgetTester tester) async {
  // The page names this computer, so a forgotten planner is said as a machine the window no longer lists.
  expect(find.textContaining('The window lists no machine for this planner'), findsOneWidget);
  expect(planningElement('detail'), findsNothing);
}
