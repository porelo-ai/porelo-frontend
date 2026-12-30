import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/planning.dart';
import '../support/world.dart';

/// Usage: the session of the assistant is on screen
Future<void> theSessionOfTheAssistantIsOnScreen(WidgetTester tester) async {
  expect(find.byKey(const Key('terminal')), findsOneWidget);
  final container = World.planning.assistantContainer;
  expect(container, isNotNull);
  expect(planningText(tester, find.byKey(const Key('running-name'))), startsWith(container!));
}
