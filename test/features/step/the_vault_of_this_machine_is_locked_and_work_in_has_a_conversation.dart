import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the vault of this machine is locked and work in {'checkout'} has a conversation
Future<void> theVaultOfThisMachineIsLockedAndWorkInHasAConversation(WidgetTester tester, String project) async {
  World.backend.theStoreIs = World.lockedStore;
  World.backend.publish([...World.backend.tasksNow, World.aConversingTask('porelo-$project-talk', project, 'talk')]);
  await World.machines.fleet.refresh(quietly: true);
  await World.settle(tester);
}
