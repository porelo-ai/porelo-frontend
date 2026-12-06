import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/device_key.dart';
import 'package:porelo_frontend/src/app/fleet_model.dart';
import 'package:porelo_frontend/src/app/machine_tools.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/provider_import.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';

import '../features/support/world.dart';

class _Machines extends Machines {
  _Machines(super.settings, {super.reach, super.tunnels});
  bool unwatched = false;

  @override
  FleetModel? watching(Machine machine) => unwatched ? null : super.watching(machine);
}

class _Tools extends MachineTools {
  _Tools() : super(MemoryDeviceKeyStore());
  int runs = 0;

  @override
  Future<T> run<T>(Future<T> Function() action) {
    runs++;
    return super.run(action);
  }
}

class _Backend extends FakeBackend {
  _Backend() : super(World.work);
  Completer<void>? gate;

  @override
  Future<Imported> importCredential({String? agent, String? configDirectory}) async {
    await gate?.future;
    return super.importCredential(agent: agent, configDirectory: configDirectory);
  }
}

class _Window {
  _Window(this.machines, this.backend);
  final _Machines machines;
  final _Backend backend;
  final shell = ShellModel();
  final tools = _Tools();
  final queued = <void Function()>[];
  final revealed = <Machine>[];
  final notWatched = <Machine>[];
  bool watching = true;
  bool open = true;

  late final importer = ProviderImport(
    machines: machines,
    shell: shell,
    stillWatching: (machine, given) {
      expect(machine, machines.current);
      expect(given, same(tools));
      return watching;
    },
    notWatchedYet: notWatched.add,
    afterFrame: queued.add,
    revealProviders: revealed.add,
    open: () => open,
  );

  Future<void> run([String? agent]) => importer.run(machines.current, tools, agent);

  void agentsOn(Machine machine) =>
      shell.choosePlace(ShellPlace(Section.machine, machine: machine, machineSection: MachineSection.agents));
}

Future<_Window> _open() async {
  final settings = Settings(MemorySettingsStore());
  await settings.load();
  final backend = _Backend();
  final machines = _Machines(settings, reach: (_) => backend, tunnels: FakeTunnels());
  await machines.of(machines.current).untilAsked();
  await Future<void>(() {});
  final window = _Window(machines, backend)..agentsOn(machines.current);
  addTearDown(() {
    window.tools.dispose();
    window.shell.dispose();
    machines.dispose();
    settings.dispose();
  });
  return window;
}

void main() {
  // Harm: a forgotten machine receives a credential import through stale tools.
  test('tools no longer watched import nothing', () async {
    final window = await _open();
    window.watching = false;
    await window.run('helper');
    expect(window.tools.runs, 0);
    expect(window.backend.imports, isEmpty);
    expect(window.notWatched, isEmpty);
    expect(window.queued, isEmpty);
  });

  // Harm: importing against a machine that has not opened uses an absent backend.
  test('a machine without a backend is reported without importing', () async {
    final window = await _open();
    window.machines.unwatched = true;
    await window.run('helper');
    expect(window.notWatched, <Machine>[window.machines.current]);
    expect(window.tools.runs, 0);
    expect(window.backend.imports, isEmpty);
    expect(window.queued, isEmpty);
  });

  for (final agent in <String?>['helper', null]) {
    // Harm: the wrong agent is imported or the providers are scrolled before the page is drawn.
    test('the requested agent $agent is imported once and revealed after the frame', () async {
      final window = await _open();
      await window.run(agent);
      expect(window.tools.runs, 1);
      expect(window.backend.imports, <String?>[agent]);
      expect(window.tools.authentication.imported, same(window.backend.theImportAnswers));
      expect(window.revealed, isEmpty);
      expect(window.queued, hasLength(1));
      window.queued.single();
      expect(window.revealed, <Machine>[window.machines.current]);
    });
  }

  // Harm: completion of an import scrolls a different machine's page.
  test('leaving for another machine before the callback reveals nothing', () async {
    final window = await _open();
    await window.run();
    window.agentsOn(const Machine(name: 'other', socketPath: '/tmp/other.sock'));
    window.queued.single();
    expect(window.revealed, isEmpty);
  });

  // Harm: completion of an import scrolls another section the person has moved to.
  test('leaving the agents section before the callback reveals nothing', () async {
    final window = await _open();
    await window.run();
    window.shell.choosePlace(ShellPlace(Section.machine, machine: window.machines.current));
    window.queued.single();
    expect(window.revealed, isEmpty);
  });

  // Harm: an import finishing after the window closes schedules work on released views.
  test('closing during the import schedules no callback', () async {
    final window = await _open();
    final held = window.backend.gate = Completer<void>();
    final importing = window.run();
    window.open = false;
    held.complete();
    await importing;
    expect(window.backend.imports, <String?>[null]);
    expect(window.queued, isEmpty);
    expect(window.revealed, isEmpty);
  });

  // Harm: a queued callback scrolls providers after the window closes.
  test('closing after scheduling prevents the reveal', () async {
    final window = await _open();
    await window.run();
    window.open = false;
    window.queued.single();
    expect(window.revealed, isEmpty);
  });
}
