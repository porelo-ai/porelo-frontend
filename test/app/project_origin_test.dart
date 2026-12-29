import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_model.dart';
import 'package:porelo_frontend/src/app/machines.dart';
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

  ProjectOnScreen project(String name, {String? hostState, bool carried = false}) => ProjectOnScreen(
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
    ),
    tasks: const [],
  );

  // Harm: a person finds their own project nowhere, or the organization's under their own.
  test("a project belongs where its machine puts it, whatever another one's name is", () {
    expect(projectOrigin(laptop, project('demo'), view), ProjectOrigin.own);
    // Another organization's machine carries one of the same name.
    expect(projectOrigin(laptop, project('demo', carried: true), view), ProjectOrigin.otherOrganization);
    expect(projectOrigin(build, project('demo'), view), ProjectOrigin.organization);
    expect(projectOrigin(build, project('demo', hostState: 'carried'), view), ProjectOrigin.organization);
    expect(
      projectOrigin(build, project('ledger', hostState: 'waiting-for-token'), view),
      ProjectOrigin.otherOrganization,
    );
    expect(projectOrigin(build, project('notes'), view), ProjectOrigin.own);
    expect(projectOrigin(laptop, project(defaultProject), view), ProjectOrigin.standing);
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
    expect(projectOrigin(at(known), project('demo', carried: true), view), ProjectOrigin.organization);
    final another = known.replaceRange(known.length - 6, known.length, 'CCCCCC');
    expect(projectOrigin(at(another), project('demo', carried: true), view), ProjectOrigin.otherOrganization);
  });

  test('without the organization, what a host carries is not the person\'s own', () {
    expect(projectOrigin(laptop, project('notes'), null), ProjectOrigin.own);
    expect(projectOrigin(build, project('demo', carried: true), null), ProjectOrigin.otherOrganization);
  });
}
