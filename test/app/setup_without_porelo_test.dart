import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart' show HostIdentityUnreached;
import 'package:porelo_frontend/src/app/host_runs.dart';
import 'package:porelo_frontend/src/app/host_session.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_host/porelo_host.dart';

import '../features/support/world.dart' show FakeBackend;
import '../support/host_organization.dart';
import '../support/host_process.dart';
import '../support/kept_host.dart';
import '../support/signed_host.dart';

/// Setting a server up from a computer with no Porelo of its own: a Windows without WSL, a Mac.
void main() {
  for (final installed in [false, true]) {
    // Harm: without a Porelo here no server can be set up, since the vault of one is asked first; or with one, a shut
    // vault is passed over and the server gets new keys.
    test('a vault nobody reaches ${installed ? 'keeps' : 'does not keep'} a setup from starting', () async {
      final settings = Settings(MemorySettingsStore());
      final machines = Machines(settings, reach: (_) => FakeBackend(const []), tunnels: RecordingTunnels());
      final started = <List<String>>[];
      final said = <String>[];
      final runs = HostRuns(
        machines,
        hostAccess: await HostFixture().access(settings),
        environment: {'XDG_STATE_HOME': Directory.systemTemp.path},
        identities: () async => throw const HostIdentityUnreached('Porelo runs in a WSL distribution on Windows.'),
        poreloHere: () => installed,
        say: said.add,
      );
      addTearDown(() {
        runs.dispose();
        machines.dispose();
        settings.dispose();
      });
      final run = runs.start(
        project: 'orchard',
        record: signedSetup,
        session: HostSession(
          executable: 'porelo-host',
          arguments: signedSetup.arguments(),
          start: (_, arguments) async {
            started.add(arguments);
            return HostProcess()
              ..line(const Step('up', StepState.done, address: '203.0.113.7'))
              ..line(Step('host', StepState.host, host: PreparedHost.read(sshCompletion())))
              ..end(0);
          },
        ),
        settings: settings,
      );
      await run.finished;
      if (installed) {
        expect(started, isEmpty);
        expect(run.session.state, HostRunState.refused);
        return;
      }
      expect(run.ready, isTrue, reason: '${run.problem}');
      expect(started.single, isNot(contains('--identity-stdin')));
      expect(said, contains(contains('no Porelo-Vault that could keep an identity of orchard')));
    });
  }
}
