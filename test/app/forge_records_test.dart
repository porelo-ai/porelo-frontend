import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';
import 'package:porelo_frontend/src/app/forge_records.dart';

import '../support/forge_accounts.dart';

/// The github adapter serving a review instance at [address], its comments read as [comments].
AdapterInfo _serving(String address, {String comments = 'EXTENDED', String service = 'review'}) => AdapterInfo(
  adapter: 'github',
  instances: [AdapterInstance(service: service, address: address, comments: comments)],
);

void main() {
  late Map<String, _Machine> watched;
  late DateTime at;
  late ForgeRecords records;

  setUp(() {
    watched = {'laptop': _Machine()};
    at = DateTime.utc(2026, 11, 25, 12);
    records = ForgeRecords(
      machines: () => [for (final MapEntry(:key, :value) in watched.entries) (name: key, backend: value)],
      now: () => at,
    );
  });

  Future<void> look() async {
    records.look();
    await pumpEventQueue();
  }

  // Harm: a machine is asked on every change of any machine, or a machine watched later is never read.
  test('each watched machine is read once, also one watched later', () async {
    await look();
    await look();
    watched['fedora'] = _Machine();
    await look();

    expect(watched['laptop']!.asked, 1);
    expect(watched['fedora']!.asked, 1);
  });

  // Harm: the person reads a forge's comments as trusted or extended where the machine's project file says otherwise,
  // or the machine's silence is shown as one of the two.
  test("a machine's review instances are kept with how its tasks read their comments, silence said as that", () async {
    watched['laptop']!.serves = [
      _serving('https://github.com/', comments: 'TRUSTED'),
      _serving('https://forge.example.org/', comments: ''),
    ];

    await look();

    final on = forgesKeptByMachines(records.kept, ['laptop']);
    expect(on['github.com']!.single.words, 'laptop: github, comments trusted');
    expect(on['forge.example.org']!.single.words, 'laptop: github, comments not said');
  });

  // Harm: a git address is shown as a forge the machine's tasks review at, or another port is taken for the forge.
  test('only review instances are forges, a host is compared without case, and a port is part of it', () async {
    watched['laptop']!.serves = [
      _serving('https://GitHub.com/'),
      _serving('https://git.example.org/', service: 'git'),
      _serving('https://forge.example.org:8443/'),
    ];

    await look();

    expect(forgesKeptByMachines(records.kept, ['laptop']).keys, ['github.com', 'forge.example.org:8443']);
  });

  // Harm: a machine without a gate is sent for its project files, and refuses.
  test('a machine that offers no gate is not asked', () async {
    watched['laptop']!.offered = const ContractCapabilities(functions: {'Vault'}, protections: {});
    await look();
    expect(watched['laptop']!.asked, 0);
  });

  // Harm: an older Porelo, one not reached or one that refused is said to serve no forge, as if that were its answer.
  test('only a machine that was read is taken to have said which forges it serves', () async {
    watched = {'older': _Machine()..older = true, 'gone': _Machine()..unreached = true, 'refused': _Machine()};
    watched['refused']!.refusal = const DaemonRefusal('SomethingNew', {'detail': 'no'});
    await look();
    expect(records.kept['older']!.standing, KeptStanding.older);
    expect(records.kept['gone']!.standing, KeptStanding.notReached);
    expect(records.kept['refused']!.standing, KeptStanding.unreadable);
    expect(records.kept['refused']!.words, contains('refused to list its adapters'));
  });

  group('every forge the machines know', () {
    // Harm: one forge spelled in two ways is listed twice, once without the account it has.
    test('is one for each address, however a machine or an account spells it', () async {
      watched['laptop']!.serves = [_serving('https://GitHub.com/')];
      watched['fedora'] = _Machine()..serves = [_serving('https://github.com:443')];
      await look();

      final forges = centralForges(records.kept, watched.keys, [accountAt('https://github.com/')], on: 'laptop');

      expect([for (final each in forges) each.host], ['github.com']);
      expect([for (final each in forges.single.on) each.machine], ['laptop', 'fedora']);
      expect([for (final each in forges.single.held) each.id], ['mine']);
    });

    // Harm: another port or an unencrypted address of a host is taken for its forge, with that one's account.
    test('keeps a port and another scheme apart', () {
      expect(forgeHostOf('https://forge.example.org/'), 'forge.example.org');
      expect(forgeHostOf('forge.example.org'), 'forge.example.org');
      expect(forgeHostOf('https://forge.example.org:8443/'), 'forge.example.org:8443');
      expect(forgeHostOf('http://forge.example.org/'), 'http://forge.example.org');
      expect(forgeHostOf(''), isNull);
    });

    // Harm: the person is told they have an account where only a project of the machine has one.
    // Harm: a model's key or a homeserver's token is shown as a forge, and the person signs in there for repositories.
    test('counts no account of a service that is no forge', () async {
      watched['laptop']!.serves = const [
        AdapterInfo(
          adapter: 'forgejo',
          services: [AdapterService(name: 'review')],
        ),
        AdapterInfo(
          adapter: 'matrix',
          services: [AdapterService(name: 'transport')],
        ),
      ];
      await look();

      CredentialRecord held(String adapter, String host, String kind) => CredentialRecord(
        id: adapter,
        instance: CredentialInstance(adapter: adapter, address: 'https://$host/'),
        holder: const CredentialHolder(kind: 'PERSON'),
        kind: kind,
      );
      final forges = centralForges(
        records.kept,
        ['laptop'],
        [
          held('anthropic', 'api.example.com', 'api-key'),
          held('matrix', 'matrix.example.org', 'token'),
          held('forgejo', 'forge.example.org', 'token'),
          held('git', 'git.example.org', 'ssh-key'),
        ],
        on: 'laptop',
      );

      expect([for (final each in forges) each.host], ['forge.example.org', 'git.example.org']);
    });

    // Harm: a forge the person has an account at is missing from the list and its count, since an adapter of the same
    // name on another machine serves something else.
    test('stays listed whatever an adapter of the same name serves on another machine', () async {
      AdapterInfo forgejo(String service) => AdapterInfo(
        adapter: 'forgejo',
        services: [AdapterService(name: service)],
      );
      watched['laptop']!.serves = [forgejo('review')];
      watched['fedora'] = _Machine()..serves = [forgejo('transport')];
      await look();
      const held = CredentialRecord(
        id: 'mine',
        instance: CredentialInstance(adapter: 'forgejo', address: 'https://forge.example.org/'),
        holder: CredentialHolder.person,
        kind: 'token',
      );
      List<String> hostsOn(String machine) => [
        for (final each in centralForges(records.kept, watched.keys, [held], on: machine)) each.host,
      ];

      expect(hostsOn('laptop'), ['forge.example.org']);
      expect(hostsOn('fedora'), isEmpty, reason: 'there it is no forge');
    });

    CredentialRecord keyAt(String address, {String id = 'key'}) => CredentialRecord(
      id: id,
      instance: CredentialInstance(adapter: 'git', address: address),
      holder: CredentialHolder.person,
      kind: 'ssh-key',
      source: 'AGENT',
      present: true,
    );

    // Harm: a forge reached with a token and with a key is listed and counted twice, each time without the other.
    for (final (what, over, key, expected) in const [
      ('its key', ['https://github.com/'], 'ssh://github.com/', {'github.com': 2}),
      ('a key with a port', ['https://github.com/'], 'ssh://github.com:2222/', {'github.com': 2}),
      (
        'a port of its own',
        ['https://forge.example.org:8443/'],
        'ssh://forge.example.org/',
        {'forge.example.org:8443': 2},
      ),
      (
        'the forge without a port, where one has none',
        ['https://forge.example.org/', 'https://forge.example.org:8443/'],
        'ssh://forge.example.org/',
        {'forge.example.org': 2, 'forge.example.org:8443': 1},
      ),
      (
        'no forge, where nothing says which',
        ['https://forge.example.org:8443/', 'https://forge.example.org:9443/'],
        'ssh://forge.example.org/',
        {'forge.example.org:8443': 1, 'forge.example.org:9443': 1, 'ssh://forge.example.org': 1},
      ),
      ('no other host', ['https://github.com/'], 'ssh://codeberg.org/', {'github.com': 1, 'ssh://codeberg.org': 1}),
    ]) {
      test('has a key joined to $what', () {
        final forges = centralForges(const {}, const [], [
          for (final (index, each) in over.indexed) accountAt(each, id: 'token-$index'),
          keyAt(key),
        ], on: 'laptop');
        expect({for (final each in forges) each.host: each.held.length}, expected);
      });
    }

    test('stands where only a key is there', () {
      expect(
        centralForges(const {}, const [], [keyAt('ssh://codeberg.org/')], on: 'laptop').single.held.single.id,
        'key',
      );
    });

    test('counts no account that is not the person\'s', () {
      const held = CredentialRecord(
        id: 'of-a-project',
        instance: CredentialInstance(adapter: 'github', address: 'https://github.com/'),
        holder: CredentialHolder(kind: 'PROJECT', identity: 'api'),
        kind: 'token',
        source: 'VAULT',
        present: true,
      );
      expect(centralForges(const {}, const [], [held], on: 'laptop'), isEmpty);
    });

    // Harm: a page reads one machine and acts on another.
    test(
      'is acted on at the machine shown where that one serves it or holds its account, else where it is served',
      () async {
        watched['laptop']!.serves = [_serving('https://github.com/')];
        watched['fedora'] = _Machine()
          ..serves = [_serving('https://github.com/'), _serving('https://forge.example.org/')];
        await look();

        final forges = {
          for (final each in centralForges(records.kept, watched.keys, [
            accountAt('https://mine.example.org/'),
          ], on: 'laptop'))
            each.host: each,
        };

        expect(forges['github.com']!.machineFor('fedora'), 'fedora');
        expect(forges['forge.example.org']!.machineFor('laptop'), 'fedora');
        expect(forges['mine.example.org']!.machineFor('laptop'), 'laptop');
      },
    );
  });

  // Harm: a machine taken out while it is asked answers late, and another added under its name shows its forges.
  test('the late answer of a machine since replaced under its name is dropped', () async {
    final first = watched['laptop']!
      ..serves = [_serving('https://old.example.org/')]
      ..hold = Completer<void>();
    await look();
    watched['laptop'] = _Machine()..serves = [_serving('https://new.example.org/')];
    first.hold!.complete();
    await look();
    await look();
    expect(forgesKeptByMachines(records.kept, ['laptop']).keys, ['new.example.org']);
  });

  // Harm: a machine not reached is asked again on every change of any machine, or never again.
  test('a machine not reached is asked again only after a while', () async {
    watched['laptop']!.unreached = true;
    await look();
    watched['laptop']!.unreached = false;
    await look();
    expect(records.kept['laptop']!.standing, KeptStanding.notReached);

    at = at.add(const Duration(minutes: 2));
    await look();
    expect(records.kept['laptop']!.standing, KeptStanding.read);
  });

  // Harm: a machine not reached stays unread until something else happens to ask it again.
  group('a machine that could not be read', () {
    /// Runs [body] on fake time, with the records made on it, so their timers run on it too.
    var ended = false;

    void onFakeTime(void Function(FakeAsync time, ForgeRecords records) body) => fakeAsync((time) {
      ended = false;
      final timed = ForgeRecords(
        machines: () => [for (final MapEntry(:key, :value) in watched.entries) (name: key, backend: value)],
        now: () => at,
      );
      body(time, timed);
      if (!ended) timed.dispose();
      time.flushTimers();
    });

    void after(FakeAsync time, Duration elapsed) {
      at = at.add(elapsed);
      time.elapse(elapsed);
    }

    for (final (failure, fail) in <(String, void Function(_Machine))>[
      ('not reached', (machine) => machine.unreached = true),
      ('refused', (machine) => machine.refusal = const DaemonRefusal('io.porelo.VaultShut', {})),
    ]) {
      test('$failure is read again by itself a minute later, once', () {
        onFakeTime((time, timed) {
          fail(watched['laptop']!);
          timed.look();
          time.flushMicrotasks();
          expect(watched['laptop']!.asked, 1);
          watched['laptop']!
            ..unreached = false
            ..refusal = null;
          after(time, const Duration(seconds: 59));
          expect(watched['laptop']!.asked, 1, reason: 'not before the minute');
          after(time, const Duration(seconds: 1));
          expect(watched['laptop']!.asked, 2, reason: 'with no other look');
          expect(timed.kept['laptop']!.standing, KeptStanding.read);
          after(time, const Duration(minutes: 5));
          expect(watched['laptop']!.asked, 2, reason: 'a machine read is not asked again');
        });
      });
    }

    test('failing again keeps one retry, not one per failure', () {
      onFakeTime((time, timed) {
        watched['laptop']!.unreached = true;
        timed.look();
        time.flushMicrotasks();
        after(time, const Duration(minutes: 1));
        expect(watched['laptop']!.asked, 2);
        timed.askAgain();
        time.flushMicrotasks();
        expect(watched['laptop']!.asked, 3);
        expect(time.pendingTimers, hasLength(1));
        after(time, const Duration(minutes: 1));
        expect(watched['laptop']!.asked, 4, reason: 'one retry a minute, however often it failed');
      });
    });

    test('a retry that comes while the clock was set back waits for the rest of the minute', () {
      onFakeTime((time, timed) {
        watched['laptop']!.unreached = true;
        timed.look();
        time.flushMicrotasks();
        watched['laptop']!.unreached = false;
        // The timer's minute passes while the clock says only half of it did.
        at = at.add(const Duration(seconds: 30));
        time.elapse(const Duration(minutes: 1));
        expect(watched['laptop']!.asked, 1);
        expect(time.pendingTimers, hasLength(1), reason: 'it waits again, for the rest');
        after(time, const Duration(seconds: 30));
        expect(watched['laptop']!.asked, 2);
      });
    });

    test('watched again under its name within the minute, it is read at once', () {
      onFakeTime((time, timed) {
        watched['laptop']!.unreached = true;
        timed.look();
        time.flushMicrotasks();
        final laptop = watched.remove('laptop')!..unreached = false;
        timed.look();
        time.flushMicrotasks();
        watched['laptop'] = laptop;
        timed.look();
        time.flushMicrotasks();
        expect(laptop.asked, 2);
      });
    });

    test('no longer watched, or after dispose, it is not asked again', () {
      onFakeTime((time, timed) {
        watched['laptop']!.unreached = true;
        watched['other'] = _Machine()..unreached = true;
        timed.look();
        time.flushMicrotasks();
        expect(time.pendingTimers, hasLength(2));
        final other = watched.remove('other')!;
        timed.look();
        time.flushMicrotasks();
        expect(time.pendingTimers, hasLength(1), reason: 'the retry of the machine no longer watched is gone');
        timed.dispose();
        ended = true;
        expect(time.pendingTimers, isEmpty, reason: 'none outlives the records');
        after(time, const Duration(minutes: 3));
        expect((watched['laptop']!.asked, other.asked), (1, 1));
      });
    });
  });

  // Harm: a machine restarted or upgraded behind a new connection keeps showing what it served before.
  test('a machine answering through another connection is read again', () async {
    await look();
    final again = _Machine()..serves = [_serving('https://github.com/', comments: 'TRUSTED')];
    watched['laptop'] = again;

    await look();

    expect(again.asked, 1);
    expect(forgesKeptByMachines(records.kept, ['laptop'])['github.com']!.single.forge.instance.comments, 'TRUSTED');
  });

  // Harm: a machine restarted while it was being read keeps showing what its old connection answered.
  test('a machine whose connection changed while it was read is read again once that read is over', () async {
    final held = Completer<void>();
    watched['laptop']!.hold = held;
    records.look();
    await pumpEventQueue();
    final again = _Machine()..serves = [_serving('https://github.com/', comments: 'TRUSTED')];
    watched['laptop'] = again;
    records.look();
    held.complete();
    await pumpEventQueue();

    expect(again.asked, 1);
    expect(forgesKeptByMachines(records.kept, ['laptop'])['github.com']!.single.forge.instance.comments, 'TRUSTED');
  });

  // Harm: a refresh does not ask the machines, so a project file changed on a machine never shows.
  test('asking again reads every machine anew', () async {
    await look();
    watched['laptop']!.serves = [_serving('https://new.example.org/')];

    records.askAgain();
    await pumpEventQueue();

    expect(forgesKeptByMachines(records.kept, ['laptop']).keys, ['new.example.org']);
  });

  // Harm: a window closed while a machine is asked fails with a use after dispose, or keeps a machine no longer watched.
  test('a machine no longer watched is forgotten, and nothing is kept after dispose', () async {
    await look();
    watched.remove('laptop');
    await look();
    expect(records.kept, isEmpty);

    watched['late'] = _Machine()..hold = Completer<void>();
    records.look();
    records.dispose();
    watched['late']!.hold!.complete();
    await pumpEventQueue();
    expect(records.kept, isEmpty);
  });
}

/// A machine whose adapters serve what [serves] names.
class _Machine extends Fake implements FleetBackend, SaysWhatItOffers {
  @override
  ContractCapabilities? offered;

  List<AdapterInfo> serves = const [];
  bool older = false, unreached = false;
  DaemonRefusal? refusal;
  int asked = 0;

  /// Held until completed: the answer `Adapters` waits for meanwhile.
  Completer<void>? hold;

  @override
  Future<List<AdapterInfo>> adapters() async {
    asked++;
    if (older) throw const FeatureNotSupported('Adapters');
    if (unreached) throw const Disconnected('the tunnel is down');
    if (refusal case final refused?) throw refused;
    await hold?.future;
    return serves;
  }
}
