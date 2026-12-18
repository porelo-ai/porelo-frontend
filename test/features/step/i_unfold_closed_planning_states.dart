import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';
import '../support/planning.dart';
import '../support/planning_details.dart';

/// Usage: I unfold closed planning states
Future<void> iUnfoldClosedPlanningStates(WidgetTester tester) async {
  // Its button may stand outside the column's view, where nothing of it is built.
  await revealPlanning(tester, planningElement('fold-phase Done'));
  await tester.ensureVisible(planningElement('fold-phase Done'));
  await tester.tap(planningElement('fold-phase Done'));
  await World.settle(tester);
}
