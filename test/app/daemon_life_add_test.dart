import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/daemon_life.dart';
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/operations.dart';
import 'package:porelo_frontend/src/app/settings.dart';

import '../features/support/world.dart' show FakeBackend;
import '../support/signed_host.dart' show RecordingTunnels;

void main() {
  /// Adds each of [machines] in turn through the wizard's path over a store holding [saved], and gives what was said
  /// and whose page was opened. [meanwhile] comes onto the list while the wizard is open.
  Future<({List<String> said, List<String> opened, MemorySettingsStore store})> added(
    Map<String, Object?> saved,
    List<Machine> each, {
    Machine? meanwhile,
  }) async {
    final store = MemorySettingsStore(saved);
    final settings = Settings(store);
    addTearDown(settings.dispose);
    await settings.load();
    final machines = Machines(
      settings,
      reach: (_) => FakeBackend(const []),
      tunnels: RecordingTunnels(),
      thisComputersDistribution: () async => null,
    );
    addTearDown(machines.dispose);
    await machines.load();
    final said = <String>[], opened = <String>[];
    for (final machine in each) {
      await DaemonLife(machines: machines, operations: Operations()).addAMachine(
        ask: () async {
          if (meanwhile != null) await machines.add(meanwhile);
          return machine;
        },
        stillHere: () => true,
        checkWhenShown: (_) {},
        openMachine: (machine) => opened.add(machine.name),
        say: (on, words) => said.add('${on.name}: $words'),
      );
    }
    return (said: said, opened: opened, store: store);
  }

  const vm = Machine(name: 'vm', kind: 'unix', socketPath: '/run/vm.sock');

  // Harm: a machine added through the wizard is gone at the next start, with nothing saying it was never kept.
  test('a machine added while the saved list is of another version is said not kept, on it, and why', () async {
    final (:said, opened: _, :store) = await added(
      <String, Object?>{'machinesVersion': 2, 'machines': <Object?>[]},
      [vm],
    );
    expect(said.single, allOf(startsWith('vm: vm '), contains('not kept'), contains('version 2')));
    expect((await store.read())['machines'], isEmpty);
  });

  // Harm: a machine that is kept is said to be lost.
  test('a machine added to a list this window knows is kept, with nothing said', () async {
    final (:said, opened: _, :store) = await added(<String, Object?>{}, [vm]);
    expect(said, isEmpty);
    expect(await store.read(), contains('machines'));
  });

  // Harm: a machine the list turned away is said to be watched for this run, or is gone and the person is not told why.
  test('a machine whose name was taken meanwhile is said not added and why, and nothing of keeping it', () async {
    const again = Machine(name: 'vm', kind: 'unix', socketPath: '/run/other.sock');
    final (:said, :opened, store: _) = await added(
      <String, Object?>{'machinesVersion': 2, 'machines': <Object?>[]},
      [again],
      meanwhile: vm,
    );
    expect(said, ['vm: vm was not added: a machine called vm is on the list already.']);
    expect(opened, isEmpty, reason: 'the one of that name is another machine');
  });

  // Harm: a person who set Porelo up on this computer, whose entry is always there, is told that it was not added.
  test('a machine whose very entry is on the list already is not said to be missing', () async {
    const again = Machine(name: 'vm', kind: 'unix', socketPath: '/run/vm.sock');
    final (:said, opened: _, store: _) = await added(<String, Object?>{}, [again], meanwhile: vm);
    expect(said, isEmpty);
  });

  // Harm: the page of a machine called otherwise opens, and the person is not told that theirs was not added.
  test('a distribution or a VM listed meanwhile under another name is said so, and its page opens', () async {
    final before = desk;
    addTearDown(() {
      desk = before;
      Machine.thisComputersDistribution = null;
      Machine.thisComputersAccount = '';
      Machine.thisComputersVm = null;
    });
    Machine lima(String name) => Machine.lima(name: name, vm: 'work', hostKey: 'ssh-ed25519 AAAA');
    Machine wsl(String name) => Machine(name: name, socketPath: '', kind: 'wsl', distribution: 'Ubuntu');
    for (final (system, where, make) in [('windows', 'Ubuntu', wsl), ('macos', 'work', lima)]) {
      desk = Desk.of(system, const {'HOME': '/Users/somebody', 'SystemRoot': r'D:\Windows'});
      final (:said, :opened, store: _) = await added(<String, Object?>{}, [make('Mine')], meanwhile: make('Other'));
      expect(said, ['Mine: Mine was not added: $where is on the list already, as Other.'], reason: system);
      expect(opened, ['Other'], reason: system);
    }
  });
}
