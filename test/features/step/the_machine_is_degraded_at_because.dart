import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';

import '../support/world.dart';

/// Usage: the machine is degraded at {'keyring'} because {'no passphrase can be cached'}
Future<void> theMachineIsDegradedAtBecause(WidgetTester tester, String what, String why) async {
  World.backend.theHealthItReports = Health(
    probes: <Probe>[
      const Probe(name: 'podman', state: 'OK', detail: '5.2.1', action: ''),
      Probe(name: what, state: 'DEGRADED', detail: why, action: 'install keyutils'),
    ],
    // Degraded leaves it ready: the machine runs tasks, and the report says how well.
    ready: true,
  );
}
