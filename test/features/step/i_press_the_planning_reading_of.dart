import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/planning.dart';
import '../support/planning_details.dart';

/// Usage: I press the planning reading of {id}
Future<void> iPressThePlanningReadingOf(WidgetTester tester, String id) async {
  await tapPlanning(tester, planningElement('reading $id'));
  expect(find.byKey(const Key('needs-you-subtitle')), findsOneWidget);
}
