import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the task {'checkout-2'} was stopped and removed
Future<void> theTaskWasStoppedAndRemoved(WidgetTester tester, String task) async {
  expect(World.backend.stops, <String>[task]);
  expect(World.backend.removals.map((each) => each.task), <String>[task]);
}
