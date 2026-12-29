import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/machines.dart';

import '../support/world.dart';

/// Usage: the machine {'the build machine'} is added, reached over ssh as {'user@build.example.test'}
///
/// As *Add a machine* answers one it looked at. The look itself runs ssh, which no scenario does: it is proven in
/// `test/ui/add_machine_machine_test.dart`.
Future<void> theMachineIsAddedReachedOverSshAs(WidgetTester tester, String name, String host) async {
  await World.machines.add(
    Machine(
      name: name,
      socketPath: Machine.endpointFor(name),
      host: host,
      remoteSocket: '/run/user/1001/porelo/porelod.sock',
    ),
  );
  await World.settle(tester);
}
