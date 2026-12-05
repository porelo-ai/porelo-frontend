import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';
import 'package:porelo_frontend/src/app/forge.dart' show MemoryForgeTokens;
import 'package:porelo_frontend/src/app/forge_connection.dart';
import 'package:porelo_frontend/src/app/forge_records.dart';

const _github = ForgeEntry(id: 'github.com', kind: 'github', name: 'GitHub', address: 'github.com');

/// The github adapter serving a review instance at [address], its comments read as [comments].
AdapterInfo _serving(String address, {String comments = 'EXTENDED', String service = 'review'}) => AdapterInfo(
  adapter: 'github',
  instances: [AdapterInstance(service: service, address: address, comments: comments)],
);

void main() {
  late ForgeConnection forges;
  late Map<String, _Machine> watched;
  late DateTime at;
  late ForgeRecords records;

  setUp(() {
    forges = ForgeConnection(MemoryForgeTokens());
    watched = {'laptop': _Machine()};
    at = DateTime.utc(2026, 11, 25, 12);
    records = ForgeRecords(
      forges: forges,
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
    forges.entries = [_github];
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

  // Harm: a forge set up here that a machine's tasks cannot reach is never said, or stays said after it was removed.
  test(
    'a forge set up here that a read machine serves nowhere is said, and follows My forges without a new read',
    () async {
      watched['laptop']!.serves = [_serving('https://github.com/')];
      forges.entries = [_github];
      await look();
      expect(records.problems, isEmpty);

      const work = ForgeEntry(id: 'forge.example.org', kind: 'github', name: 'Work', address: 'forge.example.org');
      forges.entries = [_github, work];
      await look();
      expect(records.problems.keys, [('laptop', 'forge.example.org')]);
      expect(records.problems.values.single, contains("laptop's adapters serve no forge at forge.example.org"));

      forges.entries = [_github];
      await look();
      expect(records.problems, isEmpty);
      expect(watched['laptop']!.asked, 1, reason: 'what is set up here is compared with the answer already read');
    },
  );

  // Harm: an older Porelo, one not reached or one that refused is said to serve no forge, as if that were its answer.
  test('only a machine that was read can serve no forge; a tunnel forge is never compared', () async {
    watched = {'older': _Machine()..older = true, 'gone': _Machine()..unreached = true, 'refused': _Machine()};
    watched['refused']!.refusal = const VarlinkException('org.fuin.porelo.Tasks1.SomethingNew', {'detail': 'no'});
    watched['read'] = _Machine();
    forges.entries = [
      ForgeEntry(id: 'tunnel', kind: 'github', name: 'Host', address: 'forge.host', hostMachine: 'host'),
    ];
    await look();
    expect(records.problems, isEmpty, reason: 'a forge a tunnel serves is no forge a machine names');

    forges.entries = [_github];
    await look();
    expect(records.problems.keys, [('read', 'github.com')]);
    expect(records.kept['older']!.standing, KeptStanding.older);
    expect(records.kept['gone']!.standing, KeptStanding.notReached);
    expect(records.kept['refused']!.standing, KeptStanding.unreadable);
    expect(records.kept['refused']!.words, contains('refused to list its adapters'));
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

  // Harm: a settings file written while the window still chose a forge's comments no longer loads its forges, or is
  // written back with that choice.
  test('a forge stored with a reading of its comments loads, and is stored without it', () {
    final kept = ForgeEntry.fromJson({..._github.toJson(), 'comments': 'TRUSTED'});

    expect(kept?.address, 'github.com');
    expect(kept!.toJson().containsKey('comments'), isFalse);
  });
}

/// A machine whose adapters serve what [serves] names.
class _Machine extends Fake implements FleetBackend {
  List<AdapterInfo> serves = const [];
  bool older = false, unreached = false;
  VarlinkException? refusal;
  int asked = 0;

  /// Held until completed: the answer `Adapters` waits for meanwhile.
  Completer<void>? hold;

  @override
  Future<List<AdapterInfo>> adapters() async {
    asked++;
    if (older) throw const FeatureNotSupported('Adapters');
    if (unreached) throw const VarlinkDisconnected('the tunnel is down');
    if (refusal case final refused?) throw refused;
    await hold?.future;
    return serves;
  }
}
