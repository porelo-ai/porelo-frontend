import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: no assistant is started
Future<void> noAssistantIsStarted(WidgetTester tester) async {
  expect(World.planning.assistantsAsked, isEmpty, reason: 'the planner was asked for an assistant');
}
