import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_host/porelo_host.dart' show HostCardSsh;

import '../support/tiles.dart';
import '../support/world.dart';

const _key = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';

/// Usage: the machine is reached through its card with the ssh config {'/home/me/porelo configs/build.config'}
Future<void> theMachineIsReachedThroughItsCardWithTheSshConfig(WidgetTester tester, String config) async {
  final machine = Machine.fromHostCard(
    HostCardSsh(name: 'build', address: '203.0.113.7', sshPort: 22, hostKey: _key, login: 'mia', publicKey: _key),
    socketPath: '/tmp/world-build.sock',
    sshConfig: config,
  );
  await World.machines.add(machine);
  await World.settle(tester);
  // Chosen on the rail, as a person would, so its place is the one that is open.
  await tapOnScreen(tester, railEntryFor(machine.name));
  await World.settle(tester);
}
