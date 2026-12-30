import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: I show the planning project {'payments'}
Future<void> iShowThePlanningProject(WidgetTester tester, String project) async {
  await tester.tap(find.byKey(const Key('planning-project')).first);
  await World.settle(tester);
  // The header's choice keys its items; the board's toolbar choice is a dropdown whose items are its menu entries.
  final keyed = find.byKey(Key('planning-project-item $project'));
  final entry = find.widgetWithText(DropdownMenuItem<String>, project);
  final item = keyed.evaluate().isNotEmpty ? keyed : entry;
  expect(item, findsWidgets, reason: 'the project choice offers no $project');
  await tester.tap(item.last);
  await World.settle(tester);
}
