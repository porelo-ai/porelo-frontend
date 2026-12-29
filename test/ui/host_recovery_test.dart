// Linux only: the replacement lock guard runs a Dart child using POSIX file locks and chmod.
@Tags(['linux'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/host_runs.dart';
import 'package:porelo_frontend/src/app/host_session.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/tunnel.dart';
import 'package:porelo_host/porelo_host.dart' as host;

import '../features/support/world.dart' show FakeBackend;
import '../support/host_process.dart';
import '../support/host_organization.dart';
import '../support/host_admin.dart';

class _Tunnels extends Tunnels {
  final requested = <Machine>[];
  @override
  Future<bool> raiseFor(Machine machine, {bool onItsOwn = false}) async {
    requested.add(machine);
    return true;
  }
}

class _RestoredRuns extends HostRuns {
  _RestoredRuns(super.machines, {super.environment, super.hostAccess});
  final commands = <List<String>>[];
  @override
  HostSession sessionFor(String project, HostUpRecord record) => HostSession(
    executable: 'fake',
    arguments: record.takeDownArguments(),
    start: (_, arguments) async {
      commands.add(arguments);
      final process = HostProcess();
      process.end(65);
      return process;
    },
  );
}

Future<({Settings settings, Machines machines, HostRuns runs, _Tunnels tunnels})> _restore() async {
  final settings = Settings(
    MemorySettingsStore({
      'hostUps': {
        'demo': HostUpRecord(
          host: 'demo',
          hostName: 'orchard',
          givenAddress: '203.0.113.7',
          givenHostKey: hostKey,
          publicKey: '/keys/person.pub',
          preparedHost: host.PreparedHost.read(hostValues()),
        ).stored,
      },
      'machines': [
        const Machine(
          name: 'demo server',
          kind: 'host',
          hostProject: 'demo',
          host: 'worker@203.0.113.7',
          remoteSocket: '/run/user/1007/porelo/porelod.sock',
          socketPath: '/unused',
        ).stored,
      ],
    }),
  );

  await settings.load();
  final tunnels = _Tunnels();
  final machines = Machines(settings, reach: (_) => FakeBackend(const []), tunnels: tunnels);

  await machines.load();
  final fixture = HostFixture();
  final access = await fixture.access(settings);
  final runs = _RestoredRuns(machines, hostAccess: access, environment: {'XDG_STATE_HOME': Directory.systemTemp.path});

  return (settings: settings, machines: machines, runs: runs, tunnels: tunnels);
}

void main() {
  void dispose(({Settings settings, Machines machines, HostRuns runs, _Tunnels tunnels}) state) {
    state.runs.dispose();
    state.machines.dispose();
    state.settings.dispose();
    state.tunnels.dispose();
  }

  // Harm: a command that merely ended reads as Porelo being off the server.
  test('exit zero without the confirming line retains recovery', () async {
    final state = await _restore();
    addTearDown(() => dispose(state));
    final process = HostProcess();
    final session = HostSession(executable: 'fake', arguments: const [], start: (_, _) async => process);
    addTearDown(session.dispose);
    final pending = session.down();
    process.end(0);
    await pending;
    await state.runs.confirmDown('demo', session);
    expect(state.settings.hostUp('demo'), isNotNull);
  });
}
