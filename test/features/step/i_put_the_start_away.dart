import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: I put the start away
Future<void> iPutTheStartAway(WidgetTester tester) async {
  await World.leaveTheStart(tester);
}
