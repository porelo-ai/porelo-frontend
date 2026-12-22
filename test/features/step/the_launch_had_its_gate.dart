import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the launch had its gate
Future<void> theLaunchHadItsGate(WidgetTester tester) async {
  expect(World.backend.startedNoGate, isNotEmpty);
  expect(World.backend.startedNoGate, everyElement(isFalse));
  expect(World.backend.askedNoGate, everyElement(isFalse));
}
