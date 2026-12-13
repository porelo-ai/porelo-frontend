import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/fleet_model.dart';
import 'package:porelo_frontend/src/app/forge.dart';
import 'package:porelo_frontend/src/app/forge_connection.dart';
import 'package:porelo_frontend/src/app/machine_binding.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/organization_source.dart';
import 'package:porelo_frontend/src/app/project_forge.dart';
import 'package:porelo_frontend/src/app/project_workspace.dart';
import 'package:porelo_frontend/src/app/settings.dart';

import '../features/support/world.dart';
import '../support/organization_fixtures.dart';

const _address = 'git@github.com:acme/checkout.git';

const _github = ForgeEntry(
  id: 'github.com',
  kind: 'github',
  name: 'Work',
  address: 'github.com',
  authentication: 'token',
);

ForgeRepository _repository(String fullName) => ForgeRepository(
  fullName: fullName,
  sshUrl: 'git@github.com:$fullName.git',
  httpsUrl: 'https://github.com/$fullName.git',
  defaultBranch: 'main',
  admin: true,
  push: true,
  private: true,
);

/// A forge that records in [log] each question it is asked, and runs [whileAsked] inside who the login is.
class _Forge extends FakeForge {
  _Forge(this.log);

  final List<String> log;
  void Function()? whileAsked;

  @override
  Future<ForgeRepository> repository(String fullName) {
    log.add('repository $fullName');
    return super.repository(fullName);
  }

  @override
  Future<ForgeAccount> whoAmI() {
    log.add('who am I');
    whileAsked?.call();
    return super.whoAmI();
  }
}

typedef _Open = ({
  FleetModel fleet,
  MemoryForgeTokens tokens,
  _Forge forge,
  ForgeConnection forges,
  FixtureOrganization source,
  Organization organization,
  List<String> log,
});

/// A machine whose project `checkout` is selected, the organization naming its address [_address], and the forge
/// set up here for github.com, its token kept and reaching `acme/checkout`.
Future<_Open> _open() async {
  final log = <String>[];
  final backend = FakeBackend(World.work)..nodeId = 'here';
  final settings = Settings(MemorySettingsStore());
  await settings.load();
  final machines = Machines(settings, reach: (_) => backend, tunnels: FakeTunnels());
  final fleet = machines.of(machines.current);
  await fleet.untilAsked();
  await pumpEventQueue();
  fleet.selectProject('checkout');
  final tokens = MemoryForgeTokens();
  await tokens.write('github.com', 'ghp_accepted');
  final forge = _Forge(log)..repositoriesHere = <ForgeRepository>[_repository('acme/checkout')];
  final forges = ForgeConnection(
    tokens,
    forgeFor: (token, address) {
      forge.tokensTried.add(token);
      return forge;
    },
    workspaceFor: (repository, token) => ProjectWorkspace(repository, token, root: '/nonexistent/porelo-work'),
  )..entries = <ForgeEntry>[_github];
  final source = FixtureOrganization(organizationFor('pat'))
    ..projects = <String, ProjectView>{
      'checkout': const ProjectView(name: 'checkout', revision: 'p1', address: _address),
    };
  final organization = Organization(source);
  addTearDown(() {
    organization.dispose();
    forges.dispose();
    machines.dispose();
    settings.dispose();
  });
  return (
    fleet: fleet,
    tokens: tokens,
    forge: forge,
    forges: forges,
    source: source,
    organization: organization,
    log: log,
  );
}

/// Opens the forge of [o]'s selected project, recording each binding shown in [shown]; [withoutOrganization] gives
/// it none, and [machineName] and [stillThere] answer as the window does.
Future<void> _openIt(
  _Open o,
  List<MachineBinding> shown, {
  bool withoutOrganization = false,
  String Function()? machineName,
  bool Function()? stillThere,
}) => ProjectForge(o.forges).open(
  o.fleet,
  organization: withoutOrganization ? null : o.organization,
  machineName: machineName ?? () => 'here',
  stillThere: stillThere ?? () => true,
  show: (binding) async {
    o.log.add('shown');
    shown.add(binding);
    addTearDown(binding.dispose);
  },
);

void main() {
  group('why a project leads to no forge here', () {
    late _Open o;
    setUp(() async => o = await _open());

    String? why(KnownAddress known) => ProjectForge(o.forges).whyNoForgeFor(known);

    test('an address that could not be read says why', () {
      expect(why(const KnownAddress(problem: 'Porelo is locked')), 'its address could not be read: Porelo is locked');
    });

    test('no address, or an empty one, says it has none yet', () {
      expect(why(const KnownAddress()), 'it has no address yet');
      expect(why(const KnownAddress(address: '')), 'it has no address yet');
    });

    test('an address that names no repository on a forge says so', () {
      expect(why(const KnownAddress(address: '/srv/checkout')), 'its repository is not on a forge');
    });

    test('a forge not set up here is named by its host', () {
      expect(
        why(const KnownAddress(address: 'git@forge.example.org:acme/checkout.git')),
        'its repository is on forge.example.org, which is not set up here',
      );
    });

    test('a forge set up here leaves nothing in the way', () {
      expect(why(const KnownAddress(address: _address)), isNull);
    });
  });

  group('opening the project at its forge', () {
    test('without a project selected nothing is read or shown', () async {
      final o = await _open();
      o.fleet.selectProject(null);
      final before = o.fleet.status;
      final shown = <MachineBinding>[];

      await _openIt(o, shown);

      expect(o.fleet.status, before, reason: 'nothing is said');
      expect(o.log, isEmpty);
      expect(shown, isEmpty);
      expect(o.forge.tokensTried, isEmpty);
    });

    test('without an organization nothing is read or shown', () async {
      final o = await _open();
      final before = o.fleet.status;
      final shown = <MachineBinding>[];

      await _openIt(o, shown, withoutOrganization: true);

      expect(o.fleet.status, before, reason: 'nothing is said');
      expect(o.log, isEmpty);
      expect(shown, isEmpty);
      expect(o.forge.tokensTried, isEmpty);
    });

    test('what stands in the way is said on the machine, named for the project, and the forge is not asked', () async {
      final o = await _open();
      o.source.projects = <String, ProjectView>{
        'checkout': const ProjectView(name: 'checkout', revision: 'p1', address: 'git@forge.example.org:acme/x.git'),
      };
      final shown = <MachineBinding>[];

      await _openIt(o, shown);

      expect(o.fleet.status, 'checkout: its repository is on forge.example.org, which is not set up here.');
      expect(o.forge.tokensTried, isEmpty);
      expect(shown, isEmpty);
    });

    test('an address the organization could not read is said with why', () async {
      final o = await _open();
      o.source.refuseReads = const OrganizationRefused('the organization store is locked');
      final shown = <MachineBinding>[];

      await _openIt(o, shown);

      expect(o.fleet.status, 'checkout: its address could not be read: the organization store is locked.');
      expect(shown, isEmpty);
    });

    test('a forge without a kept token is said, and nothing is asked of it', () async {
      final o = await _open();
      await o.tokens.delete('github.com');
      final shown = <MachineBinding>[];

      await _openIt(o, shown);

      expect(o.fleet.status, 'No token is kept for Work on this computer. Give it one in Central forges.');
      expect(o.log, isEmpty);
      expect(shown, isEmpty);
    });

    // Harm: a forge set up by key is told to get a token for git, or reads with a token kept for another purpose.
    test('a forge set up by key with no page token says to add one, and nothing is asked of it', () async {
      final o = await _open();
      o.forges.entries = <ForgeEntry>[
        const ForgeEntry(id: 'github.com', kind: 'github', name: 'Work', address: 'github.com'),
      ];
      final shown = <MachineBinding>[];

      await _openIt(o, shown);

      expect(o.fleet.status, keyOnlyWords(o.forges.entries.single));
      expect(o.log, isEmpty);
      expect(shown, isEmpty);
    });

    // Harm: the page's token reaches the project's git, which pushes over HTTPS instead of by the person's key.
    test("a forge set up by key binds the project with git by key, the page's token only reading", () async {
      final o = await _open();
      o.forges.entries = <ForgeEntry>[
        const ForgeEntry(id: 'github.com', kind: 'github', name: 'Work', address: 'github.com', pageToken: true),
      ];
      final shown = <MachineBinding>[];

      await _openIt(o, shown);

      expect(shown.single.workspace.byKey, isTrue);
      expect(shown.single.workspace.gitAddress, _address);
      expect(o.forge.tokensTried, <String>['ghp_accepted']);
    });

    test('a repository the forge refuses is said in its words, and nothing is shown', () async {
      final o = await _open();
      o.forge.repositoriesHere = <ForgeRepository>[];
      final shown = <MachineBinding>[];

      await _openIt(o, shown);

      expect(o.fleet.status, 'GitHub has nothing there this token can see.');
      expect(o.log, <String>['repository acme/checkout']);
      expect(shown, isEmpty);
    });

    test('a login the forge refuses is said in its words, and nothing is shown', () async {
      final o = await _open();
      o.forge.accepts = 'ghp_other';
      final shown = <MachineBinding>[];

      await _openIt(o, shown);

      expect(o.fleet.status, startsWith('GitHub does not accept this token'));
      expect(o.log, <String>['repository acme/checkout', 'who am I']);
      expect(shown, isEmpty);
    });

    // Harm: a page opened over a window the person closed.
    test('nothing is shown once the window went while the forge answered', () async {
      final o = await _open();
      var there = true;
      o.forge.whileAsked = () => there = false;
      final shown = <MachineBinding>[];

      await _openIt(o, shown, stillThere: () => there);

      expect(o.log, <String>['repository acme/checkout', 'who am I']);
      expect(shown, isEmpty);
    });

    // Harm: the page named for a machine other than the one shown when it opened.
    test(
      'the repository and login are shown, named for the machine the window shows once the forge answered',
      () async {
        final o = await _open();
        var machine = 'here';
        o.forge.whileAsked = () => machine = 'renamed';
        final shown = <MachineBinding>[];

        await _openIt(o, shown, machineName: () => machine);

        expect(o.log, <String>['repository acme/checkout', 'who am I', 'shown']);
        final binding = shown.single;
        expect(binding.machineName, 'renamed');
        expect(binding.login, 'alice');
        expect(binding.forge, same(o.forge));
        expect(binding.workspace.repository.fullName, 'acme/checkout');
        expect(o.forge.tokensTried, <String>['ghp_accepted']);
      },
    );
  });
}
