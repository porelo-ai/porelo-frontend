import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: no discussion is started
Future<void> noDiscussionIsStarted(WidgetTester tester) async {
  expect(World.planning.discussionsAsked, isEmpty, reason: 'the planner was asked for a discussion');
  expect(World.backend.discussed, isEmpty);
}
