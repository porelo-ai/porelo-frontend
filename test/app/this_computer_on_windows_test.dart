import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/window_log.dart';

import '../features/support/world.dart';

// Guards a window on Windows that opens to a socket refusal it cannot fix, and a daemon listed twice.
void main() {
  late Desk previous;
  setUp(() {
    previous = desk;
    desk = Desk.of('windows', const <String, String>{'SystemRoot': r'D:\Windows'});
  });
  tearDown(() {
    desk = previous;
    Machine.thisComputersDistribution = null;
  });

  final opened = <String>[];
  setUp(opened.clear);

  Machines machinesWith(Map<String, Object?> stored, {String? found = 'Ubuntu'}) => Machines(
    Settings(MemorySettingsStore(stored)),
    reach: (machine) {
      if (machine.kind != 'wsl') return FakeBackend(const <Task>[]);
      opened.add(machine.distribution);
      return machine.distribution.isEmpty ? Machines.overSocket(machine) : FakeBackend(const <Task>[]);
    },
    tunnels: FakeTunnels(),
    thisComputersDistribution: () async => found,
  );

  const handAdded = <String, Object?>{
    'form': settingsForm,
    'machines': <Object?>[
      <String, Object?>{'name': 'WSL', 'kind': 'wsl', 'distribution': 'Ubuntu'},
    ],
  };

  test('a first start on Windows lists the WSL distribution as this computer, and no socket', () async {
    final machines = machinesWith(const <String, Object?>{});
    await machines.load();

    final listed = listedMachines(machines);
    expect(listed, hasLength(1));
    final only = listed.single;
    expect(only.kind, 'wsl');
    expect(only.distribution, 'Ubuntu');
    expect(only.isAlwaysListed, isTrue);
    expect(only.whyNotReachableOn(windows: true), isNull);
    expect(only.relayOn(windows: true, environment: const <String, String>{})?.kind, 'wsl');
    machines.dispose();
  });

  test('a distribution added by hand before is this computer once', () async {
    for (final found in <String?>['Ubuntu', null]) {
      final machines = machinesWith(handAdded, found: found);
      await machines.load();

      final listed = listedMachines(machines);
      expect(listed.map((each) => each.name), <String>['WSL'], reason: 'found $found');
      expect(listed.single.isAlwaysListed, isTrue);
      expect(opened.where((each) => each == 'Ubuntu'), hasLength(1), reason: 'opened once, found $found');
      machines.dispose();
      opened.clear();
    }
  });

  // Harm: a Porelo installed while the window is open is not found before the window is started again.
  test('a distribution that got its Porelo later is this computer from the next look on', () async {
    String? found;
    final machines = Machines(
      Settings(MemorySettingsStore(const <String, Object?>{})),
      reach: (machine) => machine.distribution.isEmpty ? Machines.overSocket(machine) : FakeBackend(const <Task>[]),
      tunnels: FakeTunnels(),
      thisComputersDistribution: () async => found,
    );
    addTearDown(machines.dispose);
    await machines.load();
    expect(machines.lacksPorelo(machines.all.single), isTrue);
    await machines.lookForThisComputer();
    expect(machines.lacksPorelo(machines.all.single), isTrue);
    found = 'Ubuntu';
    await machines.lookForThisComputer();
    expect(machines.all.single.distribution, 'Ubuntu');
    expect(machines.poreloIsInstalledHere, isTrue);
    expect(machines.lacksPorelo(machines.all.single), isFalse);
  });

  test('a distribution added under another name is not a second machine', () async {
    for (final found in <String?>['Ubuntu', null]) {
      final machines = machinesWith(const <String, Object?>{}, found: found);
      await machines.load();
      await machines.add(const Machine(name: 'WSL', socketPath: '', kind: 'wsl', distribution: 'Ubuntu'));

      expect(machines.all.where((each) => each.distribution == 'Ubuntu'), hasLength(1), reason: 'found $found');
      expect(machines.all.where((each) => each.distribution.isEmpty), isEmpty, reason: 'found $found');
      expect(machines.current.distribution, 'Ubuntu');
      expect(opened.where((each) => each == 'Ubuntu'), hasLength(1), reason: 'opened once, found $found');
      machines.dispose();
      opened.clear();
    }
  });

  // Harm: a window that starts well warns of a missing Porelo, so the person looks for a fault there is none of.
  group('the line that this computer has no Porelo', () {
    late Directory scratch;
    late WindowLog before;
    setUp(() {
      scratch = Directory.systemTemp.createTempSync('wsl-warning-');
      before = windowLog;
      windowLog = WindowLog('${scratch.path}/logs', keepPrivate: (_, {directory = false}) async {});
    });
    tearDown(() {
      windowLog = before;
      scratch.deleteSync(recursive: true);
    });

    Future<int> warnings(Map<String, Object?> stored, String? found) async {
      final machines = machinesWith(stored, found: found);
      // As long as `wsl.exe` takes to answer, which is when the entry naming no distribution was tried before.
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await machines.load();
      for (final each in machines.all) {
        await machines.of(each).untilAsked();
      }
      machines.dispose();
      await windowLog.ready();
      final file = File('${scratch.path}/logs/${WindowLog.fileName}');
      return file.existsSync() ? noPoreloHere.allMatches(file.readAsStringSync()).length : 0;
    }

    const withAHost = <String, Object?>{
      'form': settingsForm,
      'machines': <Object?>[
        <String, Object?>{
          'name': 'orchard',
          'host': 'me@orchard',
          'remoteSocket': '/run/user/1000/porelo/porelod.sock',
        },
      ],
    };

    for (final (what, stored) in <(String, Map<String, Object?>)>[
      ('nothing stored', const <String, Object?>{}),
      ('a machine stored', withAHost),
    ]) {
      test('is never said where one is found, with $what', () async {
        expect(await warnings(stored, 'Ubuntu'), 0);
        expect(opened, isNot(contains('')), reason: 'the entry naming no distribution is never opened');
      });

      test('is said once where there is none, with $what', () async {
        expect(await warnings(stored, null), 1);
      });
    }
  });
}
