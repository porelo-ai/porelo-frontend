import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_model.dart';

import '../features/support/world.dart';

/// A machine whose answers about its vault come when the test says.
class _SlowVault extends FakeBackend {
  _SlowVault(super.tasks);

  final List<Completer<VaultState>> asked = [];

  @override
  Future<VaultState> credentials() {
    asked.add(Completer<VaultState>());
    return asked.last.future;
  }
}

const _open = VaultState(vault: '/v', exists: true, credentials: [], readable: true);

void main() {
  Future<(FleetModel, _SlowVault)> connected() async {
    final backend = _SlowVault([World.aConversingTask('porelo-checkout-talk', 'checkout', 'talk')]);
    final fleet = FleetModel(backend);
    addTearDown(fleet.dispose);
    unawaited(fleet.connect());
    await pumpEventQueue();
    expect(backend.asked, isNotEmpty, reason: 'the vault was never asked about');
    for (final each in backend.asked) {
      each.complete(World.lockedStore);
    }
    await pumpEventQueue();
    expect(fleet.lockedVault, isNotNull);
    backend.asked.clear();
    return (fleet, backend);
  }

  // Harm: a vault just opened is said to be locked, because an older answer came in last.
  test('an older answer about the vault never replaces a newer one', () async {
    final (fleet, backend) = await connected();
    final first = fleet.refresh(quietly: true);
    await pumpEventQueue();
    final second = fleet.refresh(quietly: true);
    await pumpEventQueue();
    expect(backend.asked, hasLength(2));
    backend.asked.last.complete(_open);
    await pumpEventQueue();
    backend.asked.first.complete(World.lockedStore);
    await Future.wait([first, second]);
    expect(fleet.lockedVault, isNull);
  });

  // Harm: Needs you goes on saying that messages wait after the last work that had any is gone.
  test('no messages wait once no work has a conversation, whatever the vault answers', () async {
    final (fleet, backend) = await connected();
    backend.publish([World.aTask('porelo-checkout-alone', 'checkout')]);
    await pumpEventQueue();
    expect(fleet.lockedVault, isNull);
  });
}
