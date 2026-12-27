import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: no secret was asked to go
Future<void> noSecretWasAskedToGo(WidgetTester tester) async {
  expect(World.backend.forgottenIds, isEmpty);
  expect(World.backend.removedEntries, isEmpty);
}
