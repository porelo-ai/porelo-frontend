import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/fleet_model.dart';
import 'package:porelo_frontend/src/app/settings.dart';

import '../features/support/world.dart';
import '../support/lima.dart';

/// Which socket the interface opens when nothing has been stored yet.
///
/// One line of code, and it was silently dropped by the rework that made several machines
/// possible: `PORELO_SOCKET` stopped being read, so the window opened on the local runtime socket
/// and said it could not connect. Every test passed. This is the guard that was missing.
void main() {
  test('PORELO_SOCKET names the machine to open', () {
    final machine = Machine.local(environment: const <String, String>{'PORELO_SOCKET': '/tmp/porelo-mock.sock'});

    expect(machine.socketPath, '/tmp/porelo-mock.sock');
    expect(machine.name, 'porelo-mock.sock');
  });

  // Linux only: there is no local daemon on Windows; Porelo runs in WSL there.
  test('without it, the local daemon', () {
    final machine = Machine.local(environment: const <String, String>{});

    expect(machine.name, 'this machine');
    expect(machine.socketPath, endsWith('/porelo/porelod.sock'));
  }, tags: 'linux');

  // Harm: a saved "this machine" whose socket is no longer this computer's - a runtime folder that changed - was listed
  // beside the local one under the same name, and the side bar, keyed by name, failed to draw (seen live).
  group('this machine saved with another socket', () {
    final skip = (Platform.environment['PORELO_SOCKET'] ?? '').isNotEmpty ? 'PORELO_SOCKET names another daemon' : null;

    Future<(Machines, MemorySettingsStore)> loaded(Map<String, Object?> entry) async {
      final store = MemorySettingsStore(<String, Object?>{
        'form': settingsForm,
        'machines': <Object?>[entry],
      });
      final machines = Machines(
        Settings(store),
        reach: (machine) => FakeBackend(const <Task>[]),
        tunnels: FakeTunnels(),
      );
      await machines.load();
      return (machines, store);
    }

    test(
      'is listed once, at the local socket, and saved so',
      () async {
        final (machines, store) = await loaded(<String, Object?>{
          'name': 'this machine',
          'socket': '/gone/run/porelo/porelod.sock',
        });
        final names = listedMachines(machines).map((each) => each.name).toList();
        expect(names.toSet(), hasLength(names.length), reason: 'listed: $names');
        expect(machines.all.single.socketPath, Machine.local().socketPath);
        final saved = (await store.read())['machines']! as List<Object?>;
        expect((saved.single! as Map<String, Object?>)['socket'], Machine.local().socketPath);
        machines.dispose();
      },
      skip: skip,
      tags: 'linux',
    );

    test(
      'one reached through a tunnel keeps its way and is still listed once',
      () async {
        final (machines, store) = await loaded(<String, Object?>{
          'name': 'this machine',
          'socket': '/gone/run/porelo-tunnel.sock',
          'host': 'elsewhere',
          'remoteSocket': '/run/user/1000/porelo/porelod.sock',
        });
        final names = listedMachines(machines).map((each) => each.name).toList();
        expect(names, <String>['this machine'], reason: 'listed: $names');
        expect(machines.all.single.host, 'elsewhere');
        final saved = (await store.read())['machines']! as List<Object?>;
        expect((saved.single! as Map<String, Object?>)['host'], 'elsewhere');
        machines.dispose();
      },
      skip: skip,
      tags: 'linux',
    );
  });

  test('a machine exists before anything has been read back from disk', () {
    // The frame is drawn before load() can finish. A Machines with nothing in it yet crashed the
    // first frame, and the window that came up said it could not connect.
    final machines = Machines(Settings(MemorySettingsStore()), reach: (_) => FakeBackend(const <Task>[]));

    expect(machines.all, hasLength(1));
    expect(machines.of(machines.current), isNotNull);
    machines.dispose();
  });

  test('two machines that cannot say which node they are are not the same node', () async {
    // **Absence is not a value.** A daemon older than `Node()` answers nothing, and two machines
    // both saying nothing are not thereby one — which would be the very failure the method
    // exists to prevent, arriving from the other side.
    //
    // Held here rather than in a scenario because the state has to be exact: the local machine
    // records its id as the frame comes up, so a feature step can only ever clear one of the two.
    final machines = Machines(
      Settings(MemorySettingsStore()),
      // The features' own fake, so this is a backend that really answers rather than a stub
      // written to make one assertion pass.
      reach: (machine) => FakeBackend(const <Task>[])..nodeId = '',
      tunnels: FakeTunnels(),
    );
    await machines.add(const Machine(name: 'other', socketPath: '/tmp/other.sock'));
    // Both are connected and both answered nothing, which is the state that matters: one machine
    // could never be the same node as anything.
    await Future<void>.delayed(Duration.zero);

    expect(machines.all, hasLength(2));
    for (final machine in machines.all) {
      expect(machines.nodeOf(machine), isEmpty);
      expect(machines.sameNodeAs(machine), isEmpty);
    }
    machines.dispose();
  });

  test('a WSL distribution in the list is said to be unreachable here, and no socket is tried', () async {
    final machines = Machines(
      Settings(
        MemorySettingsStore(<String, Object?>{
          'machines': <Object?>[
            <String, Object?>{'name': 'Ubuntu on this PC', 'kind': 'wsl', 'distribution': 'Ubuntu'},
          ],
        }),
      ),
      // The window's own way for the distribution alone: this computer, listed before the stored ones are read, has none.
      reach: (machine) => machine.kind == 'wsl' ? Machines.overSocket(machine) : FakeBackend(const <Task>[]),
      tunnels: FakeTunnels(),
    );
    await machines.load();
    final machine = machines.all.single;
    final fleet = machines.of(machine);
    await fleet.connect();

    expect(machine.where, 'WSL: Ubuntu');
    expect(fleet.reachability, Reachability.unreachable);
    expect(fleet.status, contains('The WSL distribution Ubuntu is reached from Windows'));
    expect(fleet.status, isNot(contains('cannot reach')), reason: 'no socket path was tried');
    machines.dispose();
  });

  /// What a hand-edited or older settings file can contain.
  ///
  /// The load runs where nobody is waiting for it, so a throw in here does not surface as an
  /// error: the window simply opens with the machine list reduced to the local daemon, which
  /// looks exactly like having lost it.
  group('a stored machine that is not what it should be', () {
    test('a wrong type where a path belongs does not take the other machines with it, and is said', () async {
      final settings = Settings(
        MemorySettingsStore(<String, Object?>{
          'machines': <Object?>[
            <String, Object?>{'name': 'this machine', 'socket': '/run/user/1000/porelo/porelod.sock'},
            <String, Object?>{'name': 'broken', 'socket': 1000},
            <String, Object?>{
              'name': 'the build machine',
              'socket': '/tmp/build.sock',
              'host': 'user@build',
              'remoteSocket': '/run/user/1001/porelo/porelod.sock',
            },
          ],
        }),
      );

      final machines = await settings.machines();

      expect(machines.map((each) => each.name), <String>['this machine', 'broken', 'the build machine']);
      expect(machines[1].whyNotReachableHere, contains('neither a host nor a socket'));
    });

    test('an entry that is not an object at all is dropped', () async {
      final settings = Settings(
        MemorySettingsStore(<String, Object?>{
          'machines': <Object?>[
            'just a string',
            <String, Object?>{'name': 'kept', 'socket': '/tmp/k.sock'},
          ],
        }),
      );

      expect((await settings.machines()).map((each) => each.name), <String>['kept']);
    });

    test('a nameless machine is not listed: nothing could tell it from another', () async {
      final settings = Settings(
        MemorySettingsStore(<String, Object?>{
          'machines': <Object?>[
            <String, Object?>{'socket': '/tmp/nameless.sock'},
          ],
        }),
      );

      expect(await settings.machines(), isEmpty);
    });

    // Harm: a saved machine is not watched, and nothing says so.
    test('one without a name is said to be set aside', () async {
      final machines = Machines(
        Settings(
          MemorySettingsStore(<String, Object?>{
            'machines': <Object?>[
              <String, Object?>{'socket': '/tmp/nameless.sock'},
            ],
          }),
        ),
        reach: (_) => FakeBackend(const <Task>[]),
        tunnels: FakeTunnels(),
      );
      addTearDown(machines.dispose);
      await machines.load();
      expect(machines.setAside, contains('(unnamed)'));
    });
  });

  test('an empty value is not a socket path', () {
    final machine = Machine.local(environment: const <String, String>{'PORELO_SOCKET': ''});

    expect(machine.name, 'this machine');
  });

  group('the mock, shown while it runs', () {
    const mock = Machine(name: 'mock', socketPath: '/tmp/porelo-mock.sock');
    final stored = <String, Object?>{
      'machines': <Object?>[
        <String, Object?>{'name': 'this machine', 'socket': '/run/user/1000/porelo/porelod.sock'},
      ],
    };

    Machines machinesWith(Settings settings, {required bool running}) => Machines(
      settings,
      reach: (machine) => FakeBackend(const <Task>[]),
      tunnels: FakeTunnels(),
      lookFor: mock,
      answers: (socket) async => running && socket == mock.socketPath,
    );

    test('a running mock is shown beside the stored machines, and never stored', () async {
      final store = MemorySettingsStore(stored);
      final machines = machinesWith(Settings(store), running: true);
      addTearDown(machines.dispose);

      await machines.load();
      expect(machines.all.map((each) => each.name), <String>['this machine', 'mock']);

      await machines.add(const Machine(name: 'other', socketPath: '/tmp/other.sock'));
      final kept = await Settings(store).machines();
      expect(kept.map((each) => each.name), <String>['this machine', 'other']);
    });

    test('a running mock is shown on a first run too, when nothing is stored yet', () async {
      final machines = machinesWith(Settings(MemorySettingsStore()), running: true);
      addTearDown(machines.dispose);

      await machines.load();

      // Once, whether or not PORELO_SOCKET already opened it as the machine to start with.
      expect(machines.all.where((each) => each.socketPath == mock.socketPath), hasLength(1));
    });

    // Harm: Windows itself goes down when a program that opened such a socket ends.
    test('it is looked for at its socket, and on Windows never', () async {
      final linux = desk;
      addTearDown(() => desk = linux);
      final folder = Directory.systemTemp.createTempSync('mock-');
      addTearDown(() => folder.deleteSync(recursive: true));
      final asked = <Socket>[];
      final listening = await ServerSocket.bind(
        InternetAddress('${folder.path}/m.sock', type: InternetAddressType.unix),
        0,
      );
      addTearDown(listening.close);
      listening.listen((each) {
        asked.add(each);
        each.destroy();
      });
      for (final (here, shown) in [
        (linux, true),
        (Desk.of('windows', const <String, String>{'LOCALAPPDATA': r'C:\Users\somebody\AppData\Local'}), false),
      ]) {
        desk = here;
        asked.clear();
        final machines = Machines(
          Settings(MemorySettingsStore(stored)),
          reach: (machine) => FakeBackend(const <Task>[]),
          tunnels: FakeTunnels(),
          lookFor: Machine(name: 'mock', socketPath: listening.address.address),
          thisComputersDistribution: () async => null,
        );
        await machines.load();
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(machines.all.any((each) => each.name == 'mock'), shown);
        expect(asked, hasLength(shown ? 1 : 0));
        machines.dispose();
      }
    }, tags: 'linux');

    test('a mock that is not running is not shown', () async {
      final machines = machinesWith(Settings(MemorySettingsStore(stored)), running: false);
      addTearDown(machines.dispose);

      await machines.load();

      expect(machines.all.map((each) => each.name), <String>['this machine']);
    });

    test('PORELO_SOCKET moves where the mock is looked for', () {
      expect(Machine.mock(environment: const <String, String>{}), mock);
      expect(
        Machine.mock(environment: const <String, String>{'PORELO_SOCKET': '/tmp/other-mock.sock'}),
        const Machine(name: 'other-mock.sock', socketPath: '/tmp/other-mock.sock'),
      );
    });
  });

  group('on a Mac without Porelo', () {
    late Desk previous;
    late String? runtime;
    setUp(() {
      previous = desk;
      runtime = Backend.runtimeDirectory;
      desk = Desk.of('macos', const {'HOME': '/Users/somebody'});
      Backend.runtimeDirectory = null;
    });
    tearDown(() {
      desk = previous;
      Backend.runtimeDirectory = runtime;
      Machine.thisComputersVm = null;
    });

    // Harm: the VM found takes the name of a saved host that cannot be read, which is then gone from the file.
    test('a VM found by itself is named otherwise than a saved machine that cannot be read', () async {
      // In other capitals, as *Add a machine* counts them, and the first name in its place is taken alike.
      final unreadable = <Map<String, Object?>>[
        for (final name in ['Build', 'lima-build'])
          {
            'name': name,
            'host': 'build',
            'hostCard': {'name': 'build', 'login': 'porelo_alice'},
          },
      ];
      final store = MemorySettingsStore({
        'form': settingsForm,
        'machines': <Object?>[...unreadable],
      });
      final machines = Machines(
        Settings(store),
        reach: (_) => FakeBackend(const <Task>[]),
        tunnels: FakeTunnels(),
        lima:
            (FakeLima()
                  ..vms = {'build': 'Running'}
                  ..withPorelo = {'build'})
                .lima,
        poreloIsInstalledHere: () => false,
      );
      addTearDown(machines.dispose);
      await machines.load();
      expect([for (final each in machines.all) (each.name, each.vm)], [('Lima build 2', 'build')]);
      expect((await store.read())['machines'], [machines.all.single.stored, ...unreadable]);
    });

    // Harm: the VM a person added is gone without a word.
    test('a VM added under the name of the entry of the Mac takes its place, and is kept', () async {
      final store = MemorySettingsStore();
      Machines list() {
        final machines = Machines(
          Settings(store),
          reach: (_) => FakeBackend(const <Task>[]),
          tunnels: FakeTunnels(),
          lima: FakeLima().lima,
          poreloIsInstalledHere: () => false,
        );
        addTearDown(machines.dispose);
        return machines;
      }

      final machines = list();
      await machines.load();
      final standIn = machines.all.single;
      expect((standIn.name, standIn.isLima), ('this computer', false));
      final added = Machine.lima(name: standIn.name, vm: 'porelo', hostKey: FakeLima.key);
      await machines.add(added);
      expect([for (final each in machines.all) (each.name, each.vm)], [('this computer', 'porelo')]);
      expect(machines.current, added);
      expect(machines.watching(added), isNotNull);
      final again = list();
      await again.load();
      expect([for (final each in again.all) (each.name, each.vm, each.isHere)], [('this computer', 'porelo', true)]);
    });
  });

  // Harm: the login that becomes root is asked for again each time, or the machine is listed twice or no longer watched.
  test('the login that becomes root on a machine is kept with it', () async {
    final machines = Machines(
      Settings(MemorySettingsStore()),
      reach: (machine) => FakeBackend(const <Task>[]),
      tunnels: FakeTunnels(),
    );
    addTearDown(machines.dispose);
    const remote = Machine(
      name: 'elsewhere',
      socketPath: '/unused',
      host: 'agents@build.example.org',
      remoteSocket: '/run/user/1000/porelo/porelod.sock',
    );
    await machines.add(remote);
    await machines.keepRootLogin(remote, 'root@build.example.org');
    final listed = machines.all.singleWhere((each) => each.name == remote.name);
    expect(listed.asRootLogin.host, 'root@build.example.org');
    expect(listed.host, remote.host);
    expect(() => machines.of(listed), returnsNormally);
    expect(Machine.fromStored(listed.stored), listed);
  });

  // Harm: forgetting an entry as it was before a disconnect left the disconnected one listed with nothing watching it,
  // and the next page that read it failed to draw.
  test('forgetting an entry changed meanwhile leaves the entry as it is, still watched', () async {
    final machines = Machines(
      Settings(MemorySettingsStore()),
      reach: (machine) => FakeBackend(const <Task>[]),
      tunnels: FakeTunnels(),
    );
    addTearDown(machines.dispose);
    const remote = Machine(name: 'elsewhere', socketPath: '/unused');
    await machines.add(remote);
    await machines.disconnect(remote);
    await machines.forget(remote);
    final listed = machines.all.singleWhere((each) => each.name == remote.name);
    expect(listed.disconnected, isTrue);
    expect(() => machines.of(listed), returnsNormally);
  });

  // Harm: a save that failed read as kept, as an older entry of the same name was still stored.
  test('the store holds a machine only as it is now, not an older entry of its name', () async {
    final settings = Settings(MemorySettingsStore());
    const before = Machine(name: 'elsewhere', socketPath: '/unused');
    await settings.rememberMachines(const [before]);
    expect(await settings.holdsMachine(before), isTrue);
    expect(await settings.holdsMachine(before.withDisconnected(true)), isFalse);
  });
}
