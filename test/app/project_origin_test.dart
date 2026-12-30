import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_model.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/organization_source.dart';
import 'package:porelo_frontend/src/app/project_origin.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_host/porelo_host.dart' as host;

import '../features/support/world.dart';
import '../support/organization_fixtures.dart';

/// Records of each read whether it may ask the person for a token.
class _SaysWhetherItMayAsk extends FixtureOrganization {
  _SaysWhetherItMayAsk(super.view);

  final mayAsk = <bool>[];

  @override
  Future<OrganizationView> read() {
    mayAsk.add(mayAskForAToken);
    return super.read();
  }
}

void main() {
  const key = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB';
  const laptop = Machine(name: 'laptop', socketPath: '/unused');
  final build = Machine.fromHostCard(
    host.HostCardSsh(name: 'build', address: '203.0.113.7', sshPort: 22, hostKey: key, login: 'pat', publicKey: key),
    socketPath: '/unused-build',
  );
  final view = organizationFor('pat');
  late FixtureOrganization source;
  late Organization organization;

  setUp(() async {
    source = FixtureOrganization(view);
    organization = Organization(source);
    addTearDown(organization.dispose);
    await organization.refresh();
    organization.addressOf('demo');
    await pumpEventQueue();
  });

  ProjectOnScreen project(String name, {String? hostState, bool carried = false, String? from}) => ProjectOnScreen(
    project: Project(
      name: name,
      securityClass: 'guarded',
      file: '/srv/$name/project.yml',
      mirror: '',
      pending: 0,
      tasks: 0,
      running: 0,
      hostState: hostState,
      carried: carried,
      repositoryStates: [if (from != null) Repository(name: name, own: true, upstream: from)],
    ),
    tasks: const [],
  );

  // Harm: a person finds their own project nowhere, or the organization's under their own.
  test("a project belongs where its machine puts it, whatever another one's name is", () {
    expect(
      projectOrigin(laptop, project('demo', from: 'git@forge.example.org:pat/demo.git'), organization),
      ProjectOrigin.own,
    );
    // Another organization's machine carries one of the same name.
    expect(projectOrigin(laptop, project('demo', carried: true), organization), ProjectOrigin.otherOrganization);
    expect(projectOrigin(build, project('demo'), organization), ProjectOrigin.organization);
    expect(projectOrigin(build, project('demo', hostState: 'carried'), organization), ProjectOrigin.organization);
    expect(
      projectOrigin(build, project('ledger', hostState: 'waiting-for-token'), organization),
      ProjectOrigin.otherOrganization,
    );
    expect(projectOrigin(build, project('notes'), organization), ProjectOrigin.own);
    expect(projectOrigin(laptop, project(defaultProject), organization), ProjectOrigin.standing);
  });

  // Harm: the organization's project on the person's own computer passes for theirs, by its name or for want of an answer.
  test('on a computer of the person, the address its project comes from decides', () {
    ProjectOrigin of(String? from) => projectOrigin(laptop, project('demo', from: from), organization);
    expect(of('git@forge.example.org:acme/demo-project.git'), ProjectOrigin.organization);
    expect(of('https://forge.example.org/acme/demo-project'), ProjectOrigin.organization);
    expect(of(null), ProjectOrigin.notKnown);
    expect(whyOriginNotKnown(laptop, project('demo'), organization), 'the machine names no address for it');
  });

  test('while the address in the organization is not read, the origin is not known', () async {
    final unread = Organization(source);
    addTearDown(unread.dispose);
    final demo = project('demo', from: 'git@forge.example.org:acme/demo-project.git');
    expect(whyOriginNotKnown(laptop, demo, unread), 'the organization is still being read');
    await unread.refresh();
    expect(whyOriginNotKnown(laptop, demo, unread), 'its address in the organization is still being read');
    source.projects = {};
    await pumpEventQueue();
    expect(projectOrigin(laptop, demo, unread), ProjectOrigin.notKnown);
  });

  // Harm: another organization's project is shown with this one's repositories and placings.
  test('a machine with another key than the one the organization names is not its machine', () {
    final known = view.hosts.firstWhere((each) => each.name == 'build').hostKey!;
    Machine at(String hostKey) => Machine.fromHostCard(
      host.HostCardSsh(
        name: 'build',
        address: '203.0.113.7',
        sshPort: 22,
        hostKey: hostKey,
        login: 'pat',
        publicKey: key,
      ),
      socketPath: '/unused-build',
    );
    expect(projectOrigin(at(known), project('demo', carried: true), organization), ProjectOrigin.organization);
    final another = known.replaceRange(known.length - 6, known.length, 'CCCCCC');
    expect(projectOrigin(at(another), project('demo', carried: true), organization), ProjectOrigin.otherOrganization);
  });

  test('without the organization, what a host carries is not the person\'s own', () {
    expect(projectOrigin(laptop, project('notes'), null), ProjectOrigin.own);
    expect(projectOrigin(build, project('demo', carried: true), null), ProjectOrigin.otherOrganization);
  });

  group('a project surely in no organization', () {
    final there = const Machine(name: 'there', socketPath: '/nowhere/there.sock');
    late Machines machines;

    setUp(() async {
      machines = Machines(
        Settings(MemorySettingsStore()),
        reach: (machine) => FakeBackend(const [])
          ..theProjectsItHas = [
            project('notes').project,
            project('demo').project,
            project('kept', carried: true).project,
          ],
        tunnels: FakeTunnels(),
      );
      addTearDown(machines.dispose);
      await machines.load();
      await machines.add(there);
      await pumpEventQueue();
    });

    Future<bool> sure(String name, {Machine? on, Organization? of}) =>
        surelyInNoOrganization(machines, on ?? machines.all.first, name, of ?? organization);

    // Harm: a person of an organization is sent to their card, which certifies nothing there.
    test('is one of this computer that an organization read anew does not name', () async {
      expect(machines.all.first.isHere, isTrue);
      expect(await sure('notes'), isTrue);
      expect(await sure('demo'), isFalse, reason: 'the organization names it');
      expect(await sure('kept'), isFalse, reason: 'a host carries it');
      expect(await sure('gone'), isFalse, reason: 'the machine lists none of that name');
      expect(await sure(defaultProject), isFalse);
      expect(await sure('notes', on: there), isFalse, reason: "another machine's account may read an organization");
      expect(await surelyInNoOrganization(machines, machines.all.first, 'notes', null), isFalse);
    });

    // Harm: a refusal the person only reads opens a prompt for their forge token.
    test('is found without asking the person for a token', () async {
      final asks = _SaysWhetherItMayAsk(view);
      final read = Organization(asks);
      addTearDown(read.dispose);
      expect(await sure('notes', of: read), isTrue);
      expect(asks.mayAsk, [false]);
    });

    // Harm: a person of an organization is sent to their card by an answer that is old or was never given.
    test('is none while the organization was not read just now', () async {
      source.view = organizationFor('pat', stale: true);
      expect(await sure('notes'), isFalse);
      source
        ..view = view
        ..refuseReads = const OrganizationRefused('The store is out of reach.');
      expect(await sure('notes'), isFalse);
      final never = Organization(source);
      addTearDown(never.dispose);
      expect(await sure('notes', of: never), isFalse);
      source.refuseReads = const OrganizationRefused('none', reason: noOrganizationReason);
      expect(await sure('notes', of: never), isTrue);
    });
  });
}
