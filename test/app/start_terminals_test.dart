import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/common.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/start_terminals.dart';
import 'package:porelo_frontend/src/app/start_work.dart';
import 'package:porelo_host/porelo_host.dart' show HostCardSsh;

import '../features/support/world.dart';
import '../support/organization_fixtures.dart';
import '../support/said.dart';

const _key = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';

final _build = Machine.fromHostCard(
  HostCardSsh(name: 'build', address: 'build.example.org', sshPort: 22, hostKey: _key, login: 'hana', publicKey: _key),
  socketPath: '/tmp/build.sock',
  sshConfig: '/tmp/build.config',
);

void main() {
  // Harm: what one machine has taken decides what may be chosen on another.
  test('a form opened on one machine is not held to what the machine looked at since has taken', () async {
    final project = Project.from(
      said(contract.Project.fromJson, const <String, dynamic>{
        'name': 'foo',
        'securityClass': 'standard',
        'mirror': '',
        'repositories': <dynamic>[
          <String, dynamic>{'name': 'one', 'upstream': 'https://forge.example.org/one.git'},
          <String, dynamic>{'name': 'two', 'upstream': 'https://forge.example.org/two.git'},
        ],
      }),
    );
    final here = FakeBackend(const <Task>[])
      ..nodeId = 'this-computer'
      ..theProjectsItHas = <Project>[project];
    final there = FakeBackend(const <Task>[]);
    final settings = Settings(MemorySettingsStore());
    final machines = Machines(
      settings,
      reach: (machine) => machine.hostCard != null ? there : here,
      tunnels: FakeTunnels(),
    );
    final starting = StartWork();
    addTearDown(() async {
      starting.dispose();
      machines.dispose();
      settings.dispose();
      await here.stop();
      await there.stop();
    });
    final own = machines.current;
    await machines.add(_build);
    for (final machine in machines.all) {
      await machines.of(machine).untilAsked();
    }
    machines.select(machines.all.firstWhere((each) => each.hostCard != null));
    await starting.open(machines.of(own).backend, project);

    await StartTerminals(
      machines: machines,
      starting: starting,
      terminal: ({
        required title,
        required explanation,
        required machine,
        required command,
        forwardsALoginReply = false,
        stillWorking,
        cancel,
        whatCameOfIt,
      }) async => (started: false, code: null),
      grant: (_) async {},
      openTheVault: (_) async {},
      notWatchedYet: (_) {},
      open: () => true,
      hostConnections: () => FixtureConnections(const <String>['build']),
      organization: () => null,
    ).offerWhatTheHostHas('foo');

    expect(starting.notOfferedWords, isNull, reason: 'build was not what the form was opened on');
    expect(starting.takenHere, isNull);
  });
}
