import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the machine deletes secrets again
Future<void> theMachineDeletesSecretsAgain(WidgetTester tester) async {
  World.backend.removingFailsWith = null;
}
