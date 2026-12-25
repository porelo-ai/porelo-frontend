import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';

import '../support/world.dart';

/// Usage: the start on {'elsewhere'} fails
Future<void> theStartOnFails(WidgetTester tester, String machine) async {
  expect(machine, 'elsewhere', reason: 'the other machine of this world');
  World.elsewhere.launch.addError(const OperationFailed(1));
  await World.elsewhere.launch.close();
  await World.settle(tester);
}
