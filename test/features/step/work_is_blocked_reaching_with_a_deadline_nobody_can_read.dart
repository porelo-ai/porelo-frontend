import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: work is blocked reaching {'api.example.test:443'} with a deadline nobody can read
Future<void> workIsBlockedReachingWithADeadlineNobodyCanRead(WidgetTester tester, String where) async {
  World.backend.asking.add(World.blocked(where, deadline: 'soon'));
  await World.settle(tester);
}
