// The stand-in for a machine listens on a unix socket.
@Tags(['linux'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/trace.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/window_log.dart';
import 'package:porelo_frontend/src/telemetry/collector_telemetry.dart';
import 'package:porelo_frontend/src/telemetry/local_collector.dart';
import 'package:porelo_frontend/src/telemetry/telemetry.dart';
import 'package:porelo_frontend/src/wire/limit_factors.dart';
import 'package:porelo_mock/mock_daemon.dart';

import 'stand_in_collector.dart';

const _marker = 'Marker';

void main() {
  // Harm: a share, a sealed credential, a host's private key, a name or a program's words read by whoever opens the
  // collector's pages.
  test('what a call carries, what a machine answers and what is logged of it reach no collector', () async {
    final fast = LimitFactors.parse('services=0.1,polling=0.1');
    machineLimits
      ..local = 'here'
      ..keep('here', fast.line, fast);
    addTearDown(() => machineLimits.forget('here'));
    addTearDown(() => machineLimits.local = null);
    final daemon = MockDaemon();
    await daemon.start();
    addTearDown(daemon.stop);
    final collector = await StandInCollector.onLoopback();
    addTearDown(collector.close);
    final folder = Directory.systemTemp.createTempSync('sent');
    addTearDown(() => folder.deleteSync(recursive: true));
    final telemetry = CollectorTelemetry(
      choice: ValueNotifier(TraceChoice.automatic),
      environment: {LocalCollector.variable: collector.endpoint},
      version: '1',
      computer: 'desk',
      missing: (_) {},
    );
    addTearDown(telemetry.dispose);
    final log = WindowLog(folder.path, keepPrivate: (_, {directory = false}) async {})..onward = telemetry.line;
    Future<void> until(bool Function() done) async {
      final waited = Stopwatch()..start();
      while (!done()) {
        if (waited.elapsed > const Duration(seconds: 20)) fail('it did not happen: ${collector.asked}');
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    }

    await until(() => Trace.sink != null);

    final carried = <String>[];
    for (final name in ['UnlockWithShare', 'EnrollDevice', 'ReceiveCredential', 'HostIdentityKeep']) {
      daemon.method(name, (parameters) {
        carried.add('$name ${jsonEncode(parameters).contains(_marker)}');
        throw const MockRefusal('CannotSay', {
          'reason': 'the repository Marker-repository at https://Marker@example.org',
        });
      });
    }
    final client = await PoreloClient.connect(
      Backend(socketPath: daemon.socketPath, label: 'Marker-label'),
      machine: 'Marker-machine',
    );
    final calls = <Future<Object?> Function()>[
      () => client.unlockWithShare(share: 'Marker-share'),
      () => client.enrollDevice(name: 'Marker-device', share: 'Marker-share', storage: KeyslotStorage.userScoped),
      () => client.receiveCredential(sealed: 'Marker-sealed', name: 'Marker-name', kind: 'token', replace: false),
      () async => client.hostIdentityKeep('Marker-host', HostIdentity.read(_identity)),
    ];
    for (final call in calls) {
      await Trace.action('vault/unlock', () async {
        try {
          await call();
        } on Exception catch (error) {
          log.warn('Marker-task: $error', machine: 'Marker-machine', sent: 'A machine refused.', error: error);
        }
      }, attributes: const {TraceKey.action: 'vault/unlock', TraceKey.page: 'vault'});
    }
    log.error('Marker-entry');

    await until(() => collector.lines.length == 5 && collector.measures.length == 3);
    expect(carried, [
      for (final each in ['UnlockWithShare', 'EnrollDevice', 'ReceiveCredential', 'HostIdentityKeep']) '$each true',
    ]);
    expect(
      collector.spans,
      containsAll(['Vault/UnlockWithShare', 'Vault/EnrollDevice', 'Vault/ReceiveCredential', 'Vault/HostIdentityKeep']),
    );
    expect(
      File('${folder.path}/frontend.log').readAsStringSync(),
      contains(_marker),
      reason: 'the file keeps the words',
    );
    expect(jsonEncode([for (final (_, body) in collector.asked) body]), isNot(contains(_marker)));
  });
}

const _identity = {
  'host': 'Marker-host',
  'organization': {'public': 'ssh-ed25519 AAAA Marker', 'private': 'Marker-private-key'},
  'repositories': <Object>[],
  'ssh_host_keys': [
    {'type': 'ed25519', 'public': 'ssh-ed25519 AAAA Marker', 'private': 'Marker-private-key'},
  ],
};
