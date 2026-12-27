import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the secret {'credential/key-github'} was asked to go
Future<void> theSecretWasAskedToGo(WidgetTester tester, String name) async {
  expect(World.backend.removedEntries, <String>[name]);
}
