import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/machines.dart';

import '../support/tiles.dart';
import '../support/world.dart';

/// Usage: the machine is reached as a host with no card of its own
Future<void> theMachineIsReachedAsAHostWithNoCardOfItsOwn(WidgetTester tester) async {
  // A managed host whose ssh options the window builds from its kept setup, none of which a fetch here can carry.
  const machine = Machine(
    name: 'rented',
    kind: 'host',
    host: 'rented',
    hostProject: 'checkout',
    socketPath: '/tmp/world-rented.sock',
    remoteSocket: '/run/user/1000/porelo/porelod.sock',
  );
  await World.machines.add(machine);
  await World.settle(tester);
  await tapOnScreen(tester, railEntryFor(machine.name));
  await World.settle(tester);
}
