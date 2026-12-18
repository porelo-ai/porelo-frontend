import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/ui/work_page.dart';
import 'package:porelo_planning/src/board.dart' show BoardPages;
import 'package:porelo_planning/src/plans.dart' show PlansPages;

/// Usage: the work page is shown
Future<void> theWorkPageIsShown(WidgetTester tester) async {
  // Ignoring the confirmed navigation makes these fail on the actual page widgets.
  expect(find.byType(WorkPage), findsOneWidget);
  expect(find.byType(BoardPages), findsNothing);
  expect(find.byType(PlansPages), findsNothing);
}
