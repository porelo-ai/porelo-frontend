import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the machine refuses to delete a secret with {'GRANTED'}
Future<void> theMachineRefusesToDeleteASecretWith(WidgetTester tester, String reason) async {
  World.backend.removingFailsWith = reason;
}
