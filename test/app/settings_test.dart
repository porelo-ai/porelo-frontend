import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/environment_tokens.dart' show centralToken;
import 'package:porelo_frontend/src/app/loopback_carrier.dart' show CarrierBudget;
import 'package:porelo_frontend/src/app/machines.dart' show Machine;
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_host/porelo_host.dart' show PreparedHost, SecretsFile;

import '../support/host_organization.dart' show hostKey, sshCompletion;

void main() {
  // Harm: a saved local address is lost, or an invalid port is used as a homeserver.
  test('local Matrix ports load alongside old entries and survive remote port changes', () async {
    final store = MemorySettingsStore({
      'matrixPorts': {'vm': 8010, 'old': 8011, 'bad': 8012, 'high': 8013},
      'matrixLocalPorts': {'vm': 18123, 'bad': 22, 'high': 65536, 'orphan': 18124},
    });
    final settings = Settings(store);
    await settings.load();
    expect(settings.homeservers.firstWhere((e) => e.machine == 'vm').here, 18123);
    for (final name in ['old', 'bad', 'high']) {
      expect(settings.homeservers.firstWhere((e) => e.machine == name).here, isNull);
    }
    expect(settings.homeservers.where((e) => e.machine == 'orphan'), isEmpty);
    await settings.rememberHomeserver('vm', 8014);
    final again = Settings(store);
    await again.load();
    expect(again.homeservers.firstWhere((e) => e.machine == 'vm'), (machine: 'vm', port: 8014, here: 18123));
    await again.forgetHomeserver('vm');
    final saved = await store.read();
    expect((saved['matrixLocalPorts'] as Map<String, int>).containsKey('vm'), isFalse);
  });

  // Harm: one task's confirmed branch becomes another task's destination after a restart.
  test('last forwarded branches survive a restart with every identity component isolated', () async {
    final store = MemorySettingsStore();
    final settings = Settings(store);
    addTearDown(settings.dispose);
    await settings.rememberForwardedBranch('machine', 'project', 'repository', 'task', 'fix-2');
    for (final identity in [
      ('other', 'project', 'repository', 'task'),
      ('machine', 'other', 'repository', 'task'),
      ('machine', 'project', 'other', 'task'),
      ('machine', 'project', 'repository', 'other'),
      ('machine', 'project', '', 'task'),
    ]) {
      final (machine, project, repository, task) = identity;
      await settings.rememberForwardedBranch(machine, project, repository, task, 'separate');
    }
    final again = Settings(store);
    addTearDown(again.dispose);
    await again.load();
    expect(again.lastForwardedBranch('machine', 'project', 'repository', 'task'), 'fix-2');
    expect(again.lastForwardedBranch('machine', 'project', '', 'task'), 'separate');
    expect(again.lastForwardedBranch('machine', 'project', 'repository', 'absent'), isNull);
  });

  // Harm: what was kept of a removed task stays, and a later task under the same container name shows its reports as
  // read.
  test('a removal forgets the reports seen of the removed task, and keeps those of another', () async {
    final settings = Settings(MemorySettingsStore());
    addTearDown(settings.dispose);
    await settings.load();
    await settings.seeReports('laptop', 'porelo-demo-pi', 'run-1', 3);
    await settings.seeReports('laptop', 'porelo-other-pi', 'run-1', 2);

    await settings.forgetRemovedTask('laptop', 'porelo-demo-pi');

    expect(settings.reportsSeen('laptop', 'porelo-demo-pi', 'run-1'), 0);
    expect(settings.reportsSeen('laptop', 'porelo-other-pi', 'run-1'), 2, reason: 'another task keeps its own');
  });

  // Harm: reports the person read show as new again after a restart, an older number takes a newer one's place, or a
  // stored entry nobody wrote is trusted; what an earlier build kept of ideas, discussions and jobs stays in the file for
  // ever.
  test('the reports seen survive a restart, only grow, are checked when read, and old idea marks go', () async {
    final store = MemorySettingsStore({
      'ideasHanded': ['an earlier build\'s marks'],
      'discussions': ['an earlier build\'s discussions'],
      'templates': [
        {
          'name': 'nightly',
          'project': 'checkout',
          'agent': 'an-agent',
          'mode': 'UNATTENDED',
          'prompt': 'Read the mail',
        },
      ],
      'of a later build': 'kept',
      'reportsSeen': [
        {'machine': 'laptop', 'container': 'porelo-demo-pi', 'run': 'kept', 'seen': 2},
        {'machine': 'laptop', 'container': 'porelo-demo-pi', 'run': 'zero', 'seen': 0},
        {'machine': 'laptop', 'container': 'porelo-demo-pi', 'run': 'text', 'seen': '2'},
        {'machine': '', 'container': 'porelo-demo-pi', 'run': 'nameless', 'seen': 2},
        {'machine': 'laptop', 'container': 'porelo\u0000pi', 'run': 'control', 'seen': 2},
        'not an entry',
      ],
    });
    final settings = Settings(store);
    addTearDown(settings.dispose);
    await settings.load();
    expect(settings.reportsSeen('laptop', 'porelo-demo-pi', 'kept'), 2);
    for (final run in ['zero', 'text', 'nameless', 'control']) {
      expect(settings.reportsSeen('laptop', 'porelo-demo-pi', run), 0, reason: run);
    }

    await settings.seeReports('laptop', 'porelo-demo-pi', 'kept', 5);
    await settings.seeReports('laptop', 'porelo-demo-pi', 'kept', 4);
    final again = Settings(store);
    addTearDown(again.dispose);
    await again.load();

    expect(again.reportsSeen('laptop', 'porelo-demo-pi', 'kept'), 5);
    final written = await store.read();
    expect(written.containsKey('ideasHanded'), isFalse);
    expect(written.containsKey('discussions'), isFalse);
    expect(written.containsKey('templates'), isFalse, reason: 'the prompts of saved jobs do not stay for ever');
    expect(written['of a later build'], 'kept');
  });

  // Harm: malformed settings supply a branch or identity that was never confirmed.
  test('every field of a stored forward is checked before it is used', () async {
    const good = {'machine': 'machine', 'project': 'project', 'repository': '', 'task': 'task', 'branch': 'fix-2'};
    for (final field in good.keys) {
      for (final invalid in [
        null,
        7,
        false,
        <Object?>[],
        <String, Object?>{},
        '\x00',
        if (field != 'repository') '',
        if (field == 'branch') ' fix-2 ',
      ]) {
        final settings = Settings(
          MemorySettingsStore({
            'forwardedBranches': [
              {...good, field: invalid},
            ],
          }),
        );
        await settings.load();
        expect(settings.lastForwardedBranch('machine', 'project', '', 'task'), isNull, reason: '$field: $invalid');
        settings.dispose();
      }
    }
  });

  // Harm: a kept setup that names no server, or no key to know it by, is set up or taken down somewhere.
  test('a kept setup without its address or host key is not read', () {
    expect(HostUpRecord.fromStored({'hostName': 'orchard', 'publicKey': '/keys/person.pub'}), isNull);
    expect(HostUpRecord.fromStored({'hostName': 'orchard', 'givenAddress': '203.0.113.7'}), isNull);
  });

  // Harm: a host saved by name or IPv6 address is dropped at the next start, and with it the way to take Porelo off it.
  for (final address in ['orchard.example.org', '2001:db8::7']) {
    test('a host given and prepared at $address survives a restart', () async {
      final record = HostUpRecord(
        host: 'orchard',
        hostName: 'orchard',
        givenAddress: address,
        givenHostKey: hostKey,
        preparedHost: PreparedHost.read({...sshCompletion(), 'address': address}),
      );
      final store = MemorySettingsStore({
        'hostUps': {'orchard': record.stored},
      });
      final settings = Settings(store);
      addTearDown(settings.dispose);
      await settings.load();
      expect(settings.hostUp('orchard')?.givenAddress, address);
      expect(settings.hostUp('orchard')?.preparedHost?.address, address);
    });
  }

  test('tresor folders are kept separately and invalid stored fields are ignored', () async {
    final store = MemorySettingsStore(<String, Object?>{
      'tresorFolders': <Object?, Object?>{'demo': '/first', 'bad': 7, 9: '/wrong', 'empty': '', 'nul': '/a\x00b'},
    });
    final settings = Settings(store);
    await settings.load();
    expect(settings.tresorFolder('demo'), '/first');
    for (final name in ['bad', '9', 'empty', 'nul']) {
      expect(settings.tresorFolder(name), isNull);
    }
    await settings.rememberTresorFolder('other', '/second');
    await settings.rememberTresorFolder('demo', '/changed');
    final again = Settings(store);
    await again.load();
    expect(again.tresorFolder('demo'), '/changed');
    expect(again.tresorFolder('other'), '/second');
    await again.rememberTresorFolder('demo', null);
    final last = Settings(store);
    await last.load();
    expect(last.tresorFolder('demo'), isNull);
    expect(last.tresorFolder('other'), '/second');
  });

  // Harm: a host's key goes into a file the person did not choose, or one they let go is opened again.
  test(
    'the secrets file is kept by its path, a relative or broken one is ignored, and letting it go is kept',
    () async {
      final store = MemorySettingsStore(<String, Object?>{'secretsFile': 'relative.kdbx'});
      final settings = Settings(store);
      await settings.load();
      expect(settings.secretsFile, isNull);
      await settings.rememberSecretsFile('/home/person/Porelo/secrets.kdbx');
      final again = Settings(store);
      await again.load();
      expect(again.secretsFile, '/home/person/Porelo/secrets.kdbx');
      await again.rememberSecretsFile(null);
      final last = Settings(store);
      await last.load();
      expect(last.secretsFile, isNull);
    },
  );

  // Harm: on Windows the file a person chose is refused or forgotten, so the token can only be typed.
  test('on Windows the secrets file is a path of a drive, and one of Linux is ignored', () async {
    final before = desk;
    addTearDown(() => desk = before);
    desk = Desk.of('windows', const <String, String>{});
    const file = r'C:\Users\Jörg\secrets.kdbx';
    final store = MemorySettingsStore(<String, Object?>{'secretsFile': '/home/person/secrets.kdbx'});
    final settings = Settings(store);
    await settings.load();
    expect(settings.secretsFile, isNull);
    await settings.rememberSecretsFile(file);
    final again = Settings(store);
    await again.load();
    expect(again.secretsFile, file);
    expect(centralToken(file, const {}), isA<SecretsFile>());
    for (final refused in [r'secrets.kdbx', r'\secrets.kdbx', r'C:secrets.kdbx', 'C:\\a\nb.kdbx']) {
      await expectLater(settings.rememberSecretsFile(refused), throwsArgumentError, reason: refused);
    }
  });

  test('only a name Linux takes for a user is one', () {
    for (final wrong in <String>['Root', 'with space', '9lives', '', "a'b", "x'; echo marker", 'x' * 33]) {
      expect(Settings.isUserName(wrong), isFalse, reason: wrong);
    }
    expect(Settings.isUserName('builder'), isTrue);
  });

  // The harm: a second entry of one name, written by hand, was watched beside the first, so calls
  // meant for one machine went through the other's tunnel.
  test('a second machine of a name already read is dropped, the first kept', () async {
    final settings = Settings(
      MemorySettingsStore(<String, Object?>{
        'machines': <Map<String, Object?>>[
          <String, Object?>{'name': 'vm', 'socket': '/tmp/first.sock'},
          <String, Object?>{'name': 'vm', 'socket': '/tmp/second.sock'},
          <String, Object?>{'name': 'other', 'socket': '/tmp/other.sock'},
        ],
      }),
    );

    final machines = await settings.machines();

    expect(
      [for (final each in machines) '${each.name} ${each.socketPath}'],
      <String>['vm /tmp/first.sock', 'other /tmp/other.sock'],
    );
  });

  group('a saved host that cannot be read', () {
    // Its login has an underscore, which no card of a host has.
    Map<String, Object?> unreadable(String? name) => <String, Object?>{
      'name': ?name,
      'host': 'build',
      'laterField': 1,
      'hostCard': <String, Object?>{'name': 'build', 'login': 'porelo_alice'},
    };

    Future<List<Object?>> savedAfter(List<Object?> stored, {List<Machine> more = const []}) async {
      final store = MemorySettingsStore(<String, Object?>{'machines': stored});
      final settings = Settings(store);
      addTearDown(settings.dispose);
      await settings.load();
      await settings.rememberMachines([...await settings.machines(), ...more]);
      return (await store.read())['machines']! as List<Object?>;
    }

    const added = Machine(name: 'build', socketPath: '/tmp/build.sock');

    // The harm: a host the person saved is gone from the file, and nobody asked them.
    test('stays in the file as it was when a machine of its name is saved', () async {
      expect(await savedAfter([unreadable('build')], more: [added]), [added.stored, unreadable('build')]);
    });

    // The harm: any change of the list takes it, whatever is added.
    test('stays in the file beside a machine of its name that does read', () async {
      const other = Machine(name: 'other', socketPath: '/tmp/other.sock');
      expect(await savedAfter([unreadable('build'), added.stored], more: [other]), [
        added.stored,
        other.stored,
        unreadable('build'),
      ]);
    });

    // The harm: an entry the person can still mend by hand is gone at the next change, and nothing said so.
    test('stays in the file and is set aside where it has no name, its card readable or not', () async {
      final nameless = <String, Object?>{'socket': '/tmp/nameless.sock', 'laterField': 1};
      expect(await savedAfter([nameless, unreadable(null)], more: [added]), [added.stored, nameless, unreadable(null)]);
    });
  });

  // The harm: what a later version or another reader of the file wrote at its top level was lost
  // at the next save.
  test('a key this version does not know is kept when the settings are written', () async {
    final store = MemorySettingsStore(<String, Object?>{
      'fromLater': <String, Object?>{'kept': true},
      'setupDraft': null,
    });
    final settings = Settings(store);
    await settings.load();

    await settings.setRefreshSeconds(30);

    final written = await store.read();
    expect(written['fromLater'], <String, Object?>{'kept': true});
    expect(written['refreshSeconds'], 30);
  });

  // Harm: a number out of bounds, in the file or asked for, keeps more programs on a host than it takes logins.
  test('from 0 to 4 connections wait ready, two where the file says anything else', () async {
    addTearDown(() => CarrierBudget.window.ready.value = CarrierBudget.readyByDefault);
    for (final (stored, read) in [(null, 2), (0, 0), (4, 4), (5, 2), (-1, 2), ('3', 2)]) {
      final settings = Settings(MemorySettingsStore({'readyRelays': ?stored}));
      await settings.load();
      expect((settings.readyRelays, CarrierBudget.window.ready.value), (read, read), reason: '$stored');
    }
    final store = MemorySettingsStore();
    final settings = Settings(store);
    await settings.load();
    await settings.setReadyRelays(0);
    expect((await store.read())['readyRelays'], 0);
    expect(CarrierBudget.window.ready.value, 0, reason: 'it holds at once');
    await expectLater(settings.setReadyRelays(5), throwsRangeError);
    expect((settings.readyRelays, CarrierBudget.window.ready.value), (0, 0));
  });

  // The harm: a list a later version wrote, read as this version's and saved back in this version's form, which loses
  // what the later version kept in it.
  group('a machine list of a version this window does not know', () {
    final stored = <Map<String, Object?>>[
      <String, Object?>{'name': 'a', 'socket': '/tmp/a.sock', 'laterField': 1},
      <String, Object?>{'name': 'b', 'host': 'b.example', 'login': 'person'},
    ];
    for (final version in <Object?>[2, '1', 1.5, null, true]) {
      test('is not read and stays as it is through every save, as version $version', () async {
        final store = MemorySettingsStore(<String, Object?>{'machinesVersion': version, 'machines': stored});
        final settings = Settings(store);
        await settings.load();

        expect(await settings.machines(), isEmpty);
        expect(settings.machinesRead, isTrue);
        expect(
          settings.machinesOfUnknownVersion,
          version == null ? 'null' : '${version is String ? '"$version"' : version}',
        );
        await settings.rememberMachines(const [Machine(name: 'new', socketPath: '/tmp/new.sock')]);
        await settings.setRefreshSeconds(30);

        final written = await store.read();
        expect(written['refreshSeconds'], 30, reason: 'the other save happened');
        expect(written.containsKey('machinesVersion'), isTrue);
        expect(written['machinesVersion'], version);
        expect(written['machines'], stored);
        expect(await settings.holdsMachine(const Machine(name: 'new', socketPath: '/tmp/new.sock')), isFalse);
      });
    }

    for (final version in <Object?>[1, 1.0]) {
      test('of version $version is read and written as this version', () async {
        final store = MemorySettingsStore(<String, Object?>{'machinesVersion': version, 'machines': stored});
        final settings = Settings(store);
        await settings.load();

        expect([for (final each in await settings.machines()) each.name], ['a', 'b']);
        expect(settings.machinesOfUnknownVersion, isNull);
        await settings.rememberMachines(const [Machine(name: 'new', socketPath: '/tmp/new.sock')]);

        final written = await store.read();
        expect([for (final each in written['machines']! as List) (each as Map)['name']], ['new']);
        expect(written['machinesVersion'], version, reason: 'a key the window does not write is kept');
      });
    }

    test('read after the file changed to this version is written back as the file holds it', () async {
      final store = MemorySettingsStore(<String, Object?>{'machinesVersion': 2, 'machines': stored});
      final settings = Settings(store);
      await settings.load();
      await store.write(<String, Object?>{'machinesVersion': 1, 'machines': stored});

      expect([for (final each in await settings.machines()) each.name], ['a', 'b']);
      await settings.setRefreshSeconds(30);

      expect((await store.read())['machines'], stored);
    });

    test('with no version is read as this version', () async {
      final settings = Settings(MemorySettingsStore(<String, Object?>{'machines': stored}));
      await settings.load();
      expect([for (final each in await settings.machines()) each.name], ['a', 'b']);
      expect(settings.machinesOfUnknownVersion, isNull);
    });
  });
}
