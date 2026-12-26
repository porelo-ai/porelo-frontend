import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/host_access.dart';
import 'package:porelo_frontend/src/app/organization_source.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_host/porelo_host.dart' show PreparedHost;
import 'package:yaml/yaml.dart';

import '../support/host_organization.dart';

void main() {
  late Settings settings;
  setUp(() => settings = Settings(MemorySettingsStore()));
  tearDown(() => settings.dispose());

  group('who may prepare a host', () {
    // Harm: anybody with a card prepares a host in the organization's name.
    test('only a host admin of that very host', () async {
      final fixture = HostFixture()..adminHosts = {'orchard'};
      final access = await fixture.access(settings);
      expect(access.unavailable('orchard'), isNull);
      expect(access.unavailable('demo'), allOf(contains('Machine Admin of demo'), contains('hank')));
      expect(access.unavailable('nowhere'), allOf(contains('Organization Admin'), contains('mia')));
      await expectLater(access.check('demo'), throwsA(isA<HostAccessRefused>()));
    });

    // Harm: a dismissed admin is offered taking a machine down and meets only the machine's bare refusal; or an
    // admin is kept from it by a state the window does not know.
    test('taking down is refused only where the fresh answer says so', () async {
      final fixture = HostFixture()..adminHosts = {'orchard'};
      final access = await fixture.access(settings);
      expect(access.whyNotTakeDown('orchard'), isNull);
      expect(access.whyNotTakeDown('demo'), contains('hank'));
      expect(access.whyNotTakeDown('nowhere'), isNull, reason: 'a machine not listed is not known here');
      expect(
        (await (HostFixture()
                  ..admin = false
                  ..organizationAdmin = true)
                .access(settings))
            .whyNotTakeDown('demo'),
        isNull,
      );
    });

    // Harm: an admin on another computer is told nothing can be done, or a machine never set up is offered a take-down
    // with no address to reach.
    test('taking off from another computer goes by the card and says what it lacks', () async {
      final access = await HostFixture().access(settings);
      const set = OrganizationHost(name: 'orchard', admins: ['alice'], address: '203.0.113.7', hostKey: hostKey);
      expect(access.whatTakingOffLacks(set), isNull);
      final record = access.takingOffRecord(set)!;
      expect(record.takeDownArguments(), containsAllInOrder(['--given', '203.0.113.7', '--host-key', hostKey]));
      expect(record.publicKey, isNotEmpty);
      const unset = OrganizationHost(name: 'orchard', admins: ['alice']);
      expect(access.whatTakingOffLacks(unset), contains('never set up'));
      expect(access.takingOffRecord(unset), isNull);
      const port = OrganizationHost(
        name: 'orchard',
        admins: ['alice'],
        address: '203.0.113.7',
        port: 2222,
        hostKey: hostKey,
      );
      expect(access.whatTakingOffLacks(port), contains('2222'));
    });

    // Harm: a right taken away keeps working on what was read earlier.
    test('judged on a fresh read before a side effect', () async {
      final fixture = HostFixture();
      final access = await fixture.access(settings);
      expect(access.unavailable('orchard'), isNull);
      fixture.admin = false;
      await expectLater(access.machineFile('orchard'), throwsA(isA<HostAccessRefused>()));
    });

    // Harm: a security check rests on a state that could not be fetched, so a revoked admin's pin goes to a new host.
    test('a stale answer prepares nothing', () async {
      final fixture = HostFixture()..stale = true;
      final access = await fixture.access(settings);
      expect(access.unavailable('orchard'), contains('older state'));
      await expectLater(access.machineFile('orchard'), throwsA(isA<HostAccessRefused>()));
    });

    // Harm: nobody is told why the entry stays shut.
    test("an organization that cannot be read is said by Porelo's words, a person not proven by theirs", () async {
      final refused = HostFixture()..readRefusal = 'the forge could not say';
      expect((await refused.access(settings)).unavailable('orchard'), 'the forge could not say');
      final unproven = HostFixture();
      final proof = FixtureProof(unproven)..next = null;
      final access = await unproven.access(settings, proof: proof);
      expect(access.unavailable('orchard'), 'Your key is revoked.');
    });

    // Harm: a card under another login is taken for this person's.
    test('a proven login the organization does not answer as me is no admin', () async {
      final fixture = HostFixture()..actor = const HostAdminIdentity('hank', personFingerprint, hostKey);
      expect((await fixture.access(settings)).unavailable('orchard'), contains('no card of yours'));
    });
  });

  group('what up is handed', () {
    // Harm: up runs for 20 minutes and then finds nothing it can read.
    test('the machine file holds the settings, the forge and every key, and only root-like eyes can read it', () async {
      final fixture = HostFixture()
        ..keys = const [
          HostAdminKey(login: 'alice', key: hostKey),
          HostAdminKey(login: 'alice', key: backupKey, backup: true),
        ];
      final access = await fixture.access(settings, realFiles: true);
      final file = File(await access.machineFile('orchard'));
      final part = loadYaml(await file.readAsString())['organization'];
      expect(part['settings'], 'the unread settings');
      expect(part['known_hosts'], '$forgeLine\n');
      expect(part['pin'], 'alice $hostKey\nalice $backupKey\n');
      // Windows has no such mode to read; what the file holds is the same there.
      if (!Platform.isWindows) expect((await file.stat()).mode & 0x3f, 0, reason: 'nobody else reads it');
    });

    // Harm: an admin added since the last try is never let in, since the older file stands in the way of the new pin.
    test('a later try hands on the pin of that moment', () async {
      final fixture = HostFixture();
      final access = await fixture.access(settings, realFiles: true);
      await access.machineFile('orchard');
      fixture.keys = const [HostAdminKey(login: 'alice', key: backupKey)];
      final file = File(await access.machineFile('orchard'));
      expect(loadYaml(await file.readAsString())['organization']['pin'], 'alice $backupKey\n');
    });

    // Harm: a key the organization never took acts as the host admin of that login, and a server is rented and rooted.
    test('a key that is not the one the organization holds prepares nothing', () async {
      final fixture = HostFixture()
        ..card = const OrganizationPerson(login: 'alice', standing: CardStanding.trusted, key: 'SHA256:another');
      final access = await fixture.access(settings);
      expect(access.unavailable('orchard'), isNotNull);
      await expectLater(access.machineFile('orchard'), throwsA(isA<HostAccessRefused>()));
    });

    // Harm: a card the store refused or revoked holds no role, and still prepares a host under its login.
    for (final standing in [CardStanding.refused, CardStanding.revoked]) {
      test('a card that is ${standing.name} prepares nothing', () async {
        final fixture = HostFixture()
          ..card = OrganizationPerson(login: 'alice', standing: standing, key: adminFingerprint);
        final access = await fixture.access(settings);
        expect(access.unavailable('orchard'), isNotNull);
      });
    }

    // Harm: a host is rented and handed a key it may not believe, or a pin short of an admin who then cannot sign.
    for (final (what, others) in [
      ('first-seen', const [OrganizationPerson(login: 'hank', standing: CardStanding.notYet, key: 'SHA256:h')]),
      ('refused', const [OrganizationPerson(login: 'hank', standing: CardStanding.refused, key: 'SHA256:h')]),
      ('revoked', const [OrganizationPerson(login: 'hank', standing: CardStanding.revoked, key: 'SHA256:h')]),
      ('without a card', const <OrganizationPerson>[]),
    ]) {
      test('a host admin $what stops it, by name, with nothing written', () async {
        final fixture = HostFixture()
          ..others = others
          ..keys = const [HostAdminKey(login: 'alice', key: hostKey), HostAdminKey(login: 'hank', key: backupKey)];
        final access = await fixture.access(settings);
        expect(access.unavailable('orchard'), contains('hank'));
        await expectLater(access.machineFile('orchard'), throwsA(isA<HostAccessRefused>()));
        expect(fixture.machineFiles, isEmpty);
      });
    }

    // Harm: a person is told to wait for something that has since come, and can never prepare the host.
    test('asked again once the forge can say, it goes on with the whole pin', () async {
      final fixture = HostFixture()
        ..others = const [OrganizationPerson(login: 'hank', standing: CardStanding.notYet, key: 'SHA256:h')]
        ..keys = const [HostAdminKey(login: 'alice', key: hostKey), HostAdminKey(login: 'hank', key: backupKey)];
      final access = await fixture.access(settings);
      expect(access.unavailable('orchard'), contains('forge'));
      fixture.others = const [OrganizationPerson(login: 'hank', standing: CardStanding.trusted, key: 'SHA256:h')];
      await access.readAgain();
      expect(access.unavailable('orchard'), isNull);
      final path = await access.machineFile('orchard');
      final file = loadYaml(fixture.machineFiles[path]!) as Map;
      expect((file['organization'] as Map)['pin'], 'alice $hostKey\nhank $backupKey\n');
    });

    // Harm: no organization address is known, and a host is rented all the same, to follow nothing.
    for (final (what, fixture) in [
      ('no settings', HostFixture()..settings = null),
      ('no forge', HostFixture()..forge = null),
      ('empty settings', HostFixture()..settings = ''),
    ]) {
      test('$what answered: nothing is offered and nothing written', () async {
        final access = await fixture.access(settings);
        expect(access.unavailable('orchard'), HostAccess.noAddress);
        await expectLater(access.machineFile('orchard'), throwsA(isA<HostAccessRefused>()));
        expect(fixture.machineFiles, isEmpty);
      });
    }

    // Harm: a host is handed another organization's settings, or a changed copy, and follows the wrong one.
    test('the settings go to the host as Porelo answered them, whole', () async {
      final fixture = HostFixture()..settings = 'adapter: git\naddress: "git@example.org:acme/org.git"\n';
      final access = await fixture.access(settings);
      final path = await access.machineFile('orchard');
      final file = loadYaml(fixture.machineFiles[path]!) as Map;
      expect((file['organization'] as Map)['settings'], fixture.settings);
    });

    // Harm: `up` runs for minutes and exits well, for a host that can never follow this organization.
    test('an organization at an https address prepares nothing, and says why', () async {
      final fixture = HostFixture()..address = 'https://forge.example.org/acme/org';
      final access = await fixture.access(settings);
      expect(access.unavailable('orchard'), contains('https://forge.example.org/acme/org'));
      expect(access.unavailable('orchard'), contains('porelo setup --organization'));
      await expectLater(access.machineFile('orchard'), throwsA(isA<HostAccessRefused>()));
      expect(fixture.machineFiles, isEmpty);
    });

    test('an organization at any other address goes on, and an unsaid one is not guessed at', () async {
      for (final address in ['git@forge.example.org:acme/org.git', 'ssh://git@forge.example.org:2222/acme/org', null]) {
        final access = await (HostFixture()..address = address).access(settings);
        expect(access.unavailable('orchard'), isNull, reason: '$address');
      }
    });

    // Harm: a host is rented that could not trust its forge, and then cannot follow.
    test('no key of the forge in known_hosts stops before any file is written', () async {
      final fixture = HostFixture()..knownHosts = '';
      final access = await fixture.access(settings);
      await expectLater(
        access.machineFile('orchard'),
        throwsA(isA<HostAccessRefused>().having((each) => each.words, 'words', contains('first use is not trusted'))),
      );
    });
  });

  group('the card', () {
    PreparedHost prepared() => PreparedHost.read({
      'name': 'orchard',
      'address': '203.0.113.7',
      'ssh_host_key': hostKey,
      'services': <Object?>[],
    }, hostName: 'orchard');

    // Harm: a host with no forge is given a forge's ports on its card, and members are sent to a port nothing serves.
    test('a host naming no service gives no port', () async {
      final fixture = HostFixture();
      final access = await fixture.access(settings);
      expect(await access.writeCard(prepared()), isNull);
      final input = fixture.writes.single.input;
      expect(input.keys, unorderedEquals(['host', 'address', 'port', 'hostKey']));
      expect(fixture.writes.single.id, matches(RegExp(r'^[A-Za-z0-9._-]{1,64}$')));
    });

    // Harm: `up` run again on a host whose card is filed stops at the end, its server prepared and nothing saved.
    test('a card that says this already is not written again', () async {
      final fixture = HostFixture()
        ..cardAddress = '203.0.113.7'
        ..cardPort = 22
        ..cardHostKey = hostKey
        ..writeRefusal = 'the file says this already';
      final access = await fixture.access(settings);
      expect(await access.writeCard(prepared()), isNull);
      expect(fixture.writes, isEmpty);
    });

    // Harm: a server moved, or its service given a new port, and the card keeps sending people to the old one.
    test('a card that differs in anything the server said is written', () async {
      final moved = HostFixture()
        ..cardAddress = '203.0.113.8'
        ..cardPort = 22
        ..cardHostKey = hostKey;
      expect(await (await moved.access(settings)).writeCard(prepared()), isNull);
      expect(moved.writes, hasLength(1));

      final forge = HostFixture()
        ..cardAddress = '203.0.113.7'
        ..cardPort = 22
        ..cardHostKey = hostKey
        ..cardServices = const [HostService('forge-web', 3000, 'browser')];
      final withForge = PreparedHost.read(
        sshCompletion()
          ..['services'] = [
            {'name': 'forge-web', 'port': 3100, 'opens': 'browser', 'socket': '/run/porelo-forge/web.sock'},
            {'name': 'forge-git', 'port': 3001, 'opens': 'git', 'socket': '/run/porelo-forge/git.sock'},
          ],
        hostName: 'orchard',
      );
      expect(await (await forge.access(settings)).writeCard(withForge), isNull);
      expect(forge.writes.single.input['services'], 'forge-web=3100:browser,forge-git=3001:git');
    });

    PreparedHost withForge({int web = 3000, int git = 3001}) => PreparedHost.read(
      sshCompletion()
        ..['services'] = [
          {'name': 'forge-web', 'port': web, 'opens': 'browser', 'socket': '/run/porelo-forge/web.sock'},
          {'name': 'forge-git', 'port': git, 'opens': 'git', 'socket': '/run/porelo-forge/git.sock'},
        ],
      hostName: 'orchard',
    );
    HostFixture filed(List<HostService> services) => HostFixture()
      ..cardAddress = '203.0.113.7'
      ..cardPort = 22
      ..cardHostKey = hostKey
      ..cardServices = services;
    const telemetry = HostService('telemetry', 3310, 'browser');
    const dashboard = HostService('dashboard', 9000, 'browser');
    const forgeWeb = HostService('forge-web', 3000, 'browser');
    const forgeGit = HostService('forge-git', 3001, 'git');

    // Harm: setting up a server puts its forge in the place of a service the person listed, or loses one.
    test("what the server serves is merged by its own names, and the card's other services stay", () async {
      Future<Object?> written(List<HostService> services, {int web = 3000, int git = 3001}) async {
        final fixture = filed(services);
        expect(await (await fixture.access(settings)).writeCard(withForge(web: web, git: git)), isNull);
        return fixture.writes.singleOrNull?.input['services'];
      }

      expect(
        await written(const [telemetry, dashboard, HostService('backup', 3201, 'git')]),
        'telemetry=3310:browser,dashboard=9000:browser,backup=3201:git,forge-web=3000:browser,forge-git=3001:git',
      );
      expect(
        await written(const [dashboard, forgeWeb, forgeGit], web: 3100),
        'dashboard=9000:browser,forge-web=3100:browser,forge-git=3001:git',
      );
      // The same port for the same use is the same service, under the name the host gives it.
      expect(
        await written(const [HostService('web', 3000, 'browser'), forgeGit]),
        'forge-web=3000:browser,forge-git=3001:git',
      );
      expect(
        await written(const [forgeWeb, forgeGit], web: 3001, git: 3000),
        'forge-web=3001:browser,forge-git=3000:git',
      );
      expect(await written(const [dashboard, forgeWeb, forgeGit]), isNull);
    });

    // Harm: a card porelo refuses is asked for, and nobody is told which of its services are in the way.
    test('a list no card can hold is not written, and the words name the conflict', () async {
      Future<String?> refused(List<HostService> services, {int web = 3000}) async {
        final fixture = filed(services);
        final words = await (await fixture.access(settings)).writeCard(withForge(web: web));
        expect(fixture.writes, isEmpty);
        return words;
      }

      expect(
        await refused(const [HostService('otlp', 3000, 'telemetry')]),
        'On the card of orchard the services otlp and forge-web would both have port 3000, and each needs its own.',
      );
      expect(
        await refused(const [forgeWeb, forgeGit, dashboard], web: 9000),
        'On the card of orchard the services forge-web and dashboard would both have port 9000, and each needs its own.',
      );
      expect(
        await refused([for (var i = 0; i < 15; i++) HostService('page-$i', 9000 + i, 'browser')]),
        'The card of orchard would list 17 services, and it holds 16 at most.',
      );
      final sixteen = filed([for (var i = 0; i < 14; i++) HostService('page-$i', 9000 + i, 'browser')]);
      expect(await (await sixteen.access(settings)).writeCard(withForge()), isNull);
      expect(sixteen.writes, hasLength(1));
    });

    // Harm: a service the window cannot read is dropped from the card by setting the server up again.
    test('a card with an unread service is not written with other ports', () async {
      final unread = filed(const [telemetry])..cardServicesUnread = true;
      expect(await (await unread.access(settings)).writeCard(withForge()), contains('cannot read'));
      expect(unread.writes, isEmpty);
    });

    // Harm: a refusal is lost and the host taken for named.
    test("a refusal comes back in the store's words", () async {
      final fixture = HostFixture()..writeRefusal = 'the organization moved on';
      final access = await fixture.access(settings);
      expect(await access.writeCard(prepared()), 'the organization moved on');
    });
  });
}
