import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/daemon_life.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/operations.dart';
import 'package:porelo_frontend/src/app/settings.dart';

import '../features/support/world.dart' show FakeBackend;
import '../support/signed_host.dart' show RecordingTunnels;

void main() {
  /// Adds each of [machines] in turn through the wizard's path over a store holding [saved], and gives what was said.
  Future<(List<String>, MemorySettingsStore)> added(Map<String, Object?> saved, List<Machine> each) async {
    final store = MemorySettingsStore(saved);
    final settings = Settings(store);
    addTearDown(settings.dispose);
    await settings.load();
    final machines = Machines(settings, reach: (_) => FakeBackend(const []), tunnels: RecordingTunnels());
    addTearDown(machines.dispose);
    await machines.load();
    final said = <String>[];
    for (final machine in each) {
      await DaemonLife(machines: machines, operations: Operations()).addAMachine(
        ask: (_) async => machine,
        stillHere: () => true,
        checkWhenShown: (_) {},
        openMachine: (_) {},
        showConnections: () async {},
        say: (on, words) => said.add('${on.name}: $words'),
      );
    }
    return (said, store);
  }

  const vm = Machine(name: 'vm', kind: 'unix', socketPath: '/run/vm.sock');

  // Harm: a machine added through the wizard is gone at the next start, with nothing saying it was never kept.
  test('a machine added while the saved list is of another version is said not kept, on it, and why', () async {
    final (said, store) = await added(<String, Object?>{'machinesVersion': 2, 'machines': <Object?>[]}, [vm]);
    expect(said.single, allOf(startsWith('vm: vm '), contains('not kept'), contains('version 2')));
    expect((await store.read())['machines'], isEmpty);
  });

  // Harm: a machine that is kept is said to be lost.
  test('a machine added to a list this window knows is kept, with nothing said', () async {
    final (said, store) = await added(<String, Object?>{}, [vm]);
    expect(said, isEmpty);
    expect(await store.read(), contains('machines'));
  });

  // Harm: a machine the list turned away is said to be watched for this run.
  test('a machine of a name already listed is turned away with nothing said of keeping it', () async {
    const again = Machine(name: 'vm', kind: 'unix', socketPath: '/run/other.sock');
    final (said, _) = await added(<String, Object?>{'machinesVersion': 2, 'machines': <Object?>[]}, [vm, again]);
    expect(said, hasLength(1), reason: 'said of the first, which was added, and not of the one turned away');
  });
}
