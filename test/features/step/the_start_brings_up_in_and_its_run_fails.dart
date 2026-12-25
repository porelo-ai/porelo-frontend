import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';

import '../support/world.dart';

/// Usage: the start brings up {'porelo-checkout-nightly'} in {'checkout'}, and its run fails
Future<void> theStartBringsUpInAndItsRunFails(WidgetTester tester, String name, String project) async {
  World.backend.bringsUp(World.aTask(name, project, mode: 'UNATTENDED'));
  World.backend.launch.addError(const OperationFailed(1));
  await World.backend.launch.close();
  await World.settle(tester);
  await World.settle(tester);
}
