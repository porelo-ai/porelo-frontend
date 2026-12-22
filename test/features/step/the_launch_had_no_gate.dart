import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the launch had no gate
Future<void> theLaunchHadNoGate(WidgetTester tester) async {
  expect(World.backend.startedNoGate.last, isTrue);
  expect(World.backend.starts.last.repository, isNull);
  expect(World.backend.askedNoGate, everyElement(isTrue));
}
