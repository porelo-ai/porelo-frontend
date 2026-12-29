import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_model.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/organization_source.dart';
import 'package:porelo_frontend/src/app/project_origin.dart';
import 'package:porelo_host/porelo_host.dart' as host;

import '../support/organization_fixtures.dart';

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
}
