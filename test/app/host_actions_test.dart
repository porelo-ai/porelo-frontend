import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_host/porelo_host.dart' show HostCardSsh;
import 'package:porelo_frontend/src/app/central_release.dart';
import 'package:porelo_frontend/src/app/fleet_model.dart';
import 'package:porelo_frontend/src/app/host_actions.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/organization_source.dart';
import 'package:porelo_frontend/src/app/settings.dart';

import '../features/support/world.dart';
import '../support/organization_fixtures.dart';

/// Machines that can say, while a test wants it, that none is watched, as while one is being opened.
class _Machines extends Machines {
  _Machines(super.settings, {super.reach, super.tunnels});

  bool unwatched = false;

  @override
  FleetModel? watching(Machine machine) => unwatched ? null : super.watching(machine);
}

/// The window's side of a host's use cases, recording each step in [steps].
class _Window {
  final steps = <String>[];

  bool there = true;

  /// How many more times it answers that it is still there before it goes, where set.
  int? goesAfter;

  bool stillThere() {
    if (goesAfter case final left?) {
      if (left == 0) there = false;
      goesAfter = left - 1;
    }
    return there;
  }
}

/// The organization's server `build`, as its card names it, reached without a tunnel.
final _build = Machine(
  name: 'build',
  socketPath: '/tmp/build.sock',
  kind: 'host',
  hostCard: HostCardSsh(
    name: 'build',
    address: 'build.example.org',
    sshPort: 22,
    hostKey: 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA',
    login: 'hana',
    publicKey: 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA',
  ),
);

const List<AheadOfCentral> _ahead = [(repository: 'api', commits: 2), (repository: 'web', commits: null)];

typedef _Open = ({
  FakeBackend backend,
  _Machines machines,
  CentralReleases releases,
  FixtureConnections connections,
  _Window window,
  HostActions actions,
});

Future<_Open> _open({Iterable<String> connected = const ['build'], Organization? organization}) async {
  final backend = FakeBackend(World.work)..nodeId = 'here';
  final settings = Settings(MemorySettingsStore());
  await settings.load();
  final machines = _Machines(settings, reach: (_) => backend, tunnels: FakeTunnels());
  await machines.of(machines.current).untilAsked();
  await machines.add(_build);
  await machines.of(_build).untilAsked();
  await pumpEventQueue();
  final releases = CentralReleases();
  final connections = FixtureConnections(connected);
  addTearDown(() {
    connections.dispose();
    releases.dispose();
    machines.dispose();
    settings.dispose();
  });
  return (
    backend: backend,
    machines: machines,
    releases: releases,
    connections: connections,
    window: _Window(),
    actions: HostActions(machines: machines, releases: releases, connections: connections, organization: organization),
  );
}

void main() {
  group('bringing a project to central', () {
    Future<void> bring(
      _Open o, {
      Machine? machine,
      List<AheadOfCentral> ahead = _ahead,
      bool agrees = true,
      void Function()? onAgree,
    }) => o.actions.bringToCentral(
      machine ?? _build,
      'checkout',
      ahead,
      agree: (host) async {
        o.window.steps.add('agree? $host, listed ${o.backend.projectsListed}');
        onAgree?.call();
        return agrees;
      },
      notWatchedYet: (machine) => o.window.steps.add('not watched ${machine.name}'),
      stillThere: o.window.stillThere,
    );

    test('agreed, the repositories ahead go to central, then the machine and the host are read again', () async {
      final o = await _open();
      final listed = o.backend.projectsListed;

      await bring(o);

      expect(o.window.steps, <String>['agree? build, listed $listed']);
      expect(o.backend.centralPushes.single.project, 'checkout');
      expect(o.backend.centralPushes.single.repositories, <String>['api', 'web']);
      expect(o.backend.projectsListed, greaterThan(listed));
      expect(o.connections.asked, <String>['progress build']);
      expect(o.releases.said(_build.name, 'checkout')?.refused, isFalse);
    });

    test('nothing ahead asks nothing and brings nothing', () async {
      final o = await _open();
      final listed = o.backend.projectsListed;

      await bring(o, ahead: const <AheadOfCentral>[]);

      expect(o.window.steps, isEmpty);
      expect(o.backend.centralPushes, isEmpty);
      expect(o.backend.projectsListed, listed);
      expect(o.connections.asked, isEmpty);
    });

    test('a machine no longer listed asks nothing and brings nothing', () async {
      final o = await _open();
      await o.machines.forget(_build);

      await bring(o);

      expect(o.window.steps, isEmpty);
      expect(o.backend.centralPushes, isEmpty);
      expect(o.connections.asked, isEmpty);
    });

    test('a machine not watched yet is said, and nothing is asked', () async {
      final o = await _open();
      o.machines.unwatched = true;

      await bring(o);

      expect(o.window.steps, <String>['not watched build']);
      expect(o.backend.centralPushes, isEmpty);
    });

    test('a machine without a card is asked by its own name, and no host is asked after', () async {
      final o = await _open();

      await bring(o, machine: o.machines.current);

      expect(o.window.steps.single, startsWith('agree? this machine,'));
      expect(o.backend.centralPushes, hasLength(1));
      expect(o.connections.asked, isEmpty);
    });

    // Harm: rows that went on saying what stood at central before the person was asked.
    test('not agreed, nothing goes to central, and the machine and the host are read again all the same', () async {
      final o = await _open();
      final listed = o.backend.projectsListed;

      await bring(o, agrees: false);

      expect(o.backend.centralPushes, isEmpty);
      expect(o.backend.projectsListed, greaterThan(listed));
      expect(o.connections.asked, <String>['progress build']);
    });

    test('a host not connected to is not asked what it says', () async {
      final o = await _open(connected: const <String>[]);

      await bring(o);

      expect(o.backend.centralPushes, hasLength(1));
      expect(o.connections.asked, isEmpty);
    });

    test('a host that cannot be heard leaves the bringing as it ended', () async {
      final o = await _open();
      o.connections.refuseNext = const OrganizationRefused('build is not reached.');

      await bring(o);

      expect(o.connections.asked, <String>['progress build']);
      expect(o.releases.said(_build.name, 'checkout')?.refused, isFalse);
    });

    // Harm: a step run after the person left.
    test('a window gone before the question asks nothing and brings nothing', () async {
      final o = await _open();
      final listed = o.backend.projectsListed;
      o.window.goesAfter = 0;

      await bring(o);

      expect(o.window.steps, isEmpty);
      expect(o.backend.centralPushes, isEmpty);
      expect(o.backend.projectsListed, listed);
      expect(o.connections.asked, isEmpty);
    });

    test('a window gone while asked brings nothing and reads nothing again', () async {
      final o = await _open();
      final listed = o.backend.projectsListed;

      await bring(o, onAgree: () => o.window.there = false);

      expect(o.window.steps, hasLength(1));
      expect(o.backend.centralPushes, isEmpty);
      expect(o.backend.projectsListed, listed);
      expect(o.connections.asked, isEmpty);
    });

    test('a machine forgotten while asked brings nothing and reads nothing again', () async {
      final o = await _open();
      final listed = o.backend.projectsListed;

      await bring(o, onAgree: () => o.machines.forget(_build));

      expect(o.backend.centralPushes, isEmpty);
      expect(o.backend.projectsListed, listed);
      expect(o.connections.asked, isEmpty);
    });

    test('a window gone while the machine was read again asks the host nothing', () async {
      final o = await _open();
      final listed = o.backend.projectsListed;
      o.window.goesAfter = 3;

      await bring(o);

      expect(o.backend.centralPushes, hasLength(1));
      expect(o.backend.projectsListed, greaterThan(listed));
      expect(o.connections.asked, isEmpty);
    });
  });

  group('a server just prepared', () {
    Future<List<String>> ready(_Open o, Organization? organization, {Object? refuses}) async {
      final steps = <String>[];
      await o.actions.hostReady(
        'build',
        connect: (host) async {
          steps.add(
            'connect $host, organization read ${organization?.view != null}, '
            'wait heard ${o.connections.tokenWaitHeard(host) != null}',
          );
          if (refuses case final refusal?) throw refusal;
        },
        say: (words) => steps.add('say $words'),
      );
      return steps;
    }

    test('the organization is read and the wait for its token heard before it is connected to, then said', () async {
      final organization = Organization(FixtureOrganization(organizationFor('hana')));
      addTearDown(organization.dispose);
      final o = await _open(connected: const <String>[], organization: organization);

      final steps = await ready(o, organization);

      expect(steps, <String>[
        'connect build, organization read true, wait heard true',
        'say build is ready. It waits for your token: Give it your token… on its row or its page.',
      ]);
    });

    test('a connection refused is said with its words', () async {
      final organization = Organization(FixtureOrganization(organizationFor('hana')));
      addTearDown(organization.dispose);
      final o = await _open(connected: const <String>[], organization: organization);

      final steps = await ready(o, organization, refuses: const OrganizationRefused('build did not answer.'));

      expect(steps, <String>[
        'connect build, organization read true, wait heard true',
        'say build is ready, but this window could not connect to it yet: build did not answer.',
      ]);
    });

    test('a window reading no organization still connects, and says it is ready', () async {
      final o = await _open(connected: const <String>[]);

      final steps = await ready(o, null);

      expect(steps, <String>[
        'connect build, organization read false, wait heard true',
        'say build is ready. It waits for your token: Give it your token… on its row or its page.',
      ]);
    });
  });
}
