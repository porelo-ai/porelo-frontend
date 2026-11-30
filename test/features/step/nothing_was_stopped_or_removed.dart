import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: nothing was stopped or removed
Future<void> nothingWasStoppedOrRemoved(WidgetTester tester) async {
  expect(World.backend.stops, isEmpty);
  expect(World.backend.removals, isEmpty);
}
