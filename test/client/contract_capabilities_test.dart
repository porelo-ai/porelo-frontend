// Linux only: it stands a daemon on a unix socket, which dart:io cannot open on Windows.
@Tags(<String>['linux'])
library;

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';
import 'package:porelo_frontend/src/app/fleet_model.dart';
import 'package:porelo_mock/mock_daemon.dart';

/// What a machine says it offers, read once for each connection.
void main() {
  late MockDaemon daemon;
  late Backend backend;

  setUp(() async {
    daemon = MockDaemon();
    await daemon.start();
    addTearDown(daemon.stop);
    backend = Backend(socketPath: daemon.socketPath, label: 'orchard');
  });

  Future<ContractCapabilities> described() async => (await PoreloClient.connect(backend)).info.capabilities;

  // Harm: the window asks a machine for what it does not have, or leaves out what it has.
  test('a function is offered where the machine names it, the core always', () async {
    daemon.offered = {'TaskControl', 'Gate'};
    final said = await described();
    expect(
      [
        for (final each in ['TaskControl', 'Gate', 'Vault']) said.offers(each),
      ],
      [true, true, false],
    );

    daemon.method('Describe', (_) => {'functions': <String>[], 'protections': <String>[]});
    final none = await described();
    expect(
      [
        for (final each in ['TaskControl', 'Gate']) none.offers(each),
      ],
      [true, false],
    );
  });

  // Harm: a protection the window has no words for is dropped, and nobody learns of it.
  test('the protections come as the machine names them, an unknown one too', () async {
    daemon.protections = ['gate', 'moat'];
    expect((await described()).protections, {'gate', 'moat'});
  });

  // Harm: a machine that cannot say what it offers is worked with as if it offered everything.
  test('a machine without Describe is one this window cannot use', () async {
    daemon.remove('Describe');
    await expectLater(PoreloClient.connect(backend), throwsStateError);

    final model = FleetModel(PoreloBackend(backend));
    addTearDown(model.dispose);
    await model.connect();
    expect(model.reachability, Reachability.incompatible);
    expect(model.status, contains('does not say what it offers'));
  });

  // Harm: the machine stays at "connecting" for good, with no word and no further try.
  test('a machine that fails to say it, or says it unreadably, is tried again', () async {
    final model = FleetModel(PoreloBackend(backend), retryAfter: const Duration(hours: 1));
    addTearDown(model.dispose);
    daemon.fails('Describe', 'Failed', {'message': 'not now'});
    await model.connect();
    expect(model.reachability, Reachability.unreachable);

    daemon.method('Describe', (_) => {'functions': 'all'});
    await model.connect();
    expect(model.reachability, Reachability.unreachable);
  });

  // Harm: what a machine offered before it was exchanged is still asked of the one that answers now.
  test('each connection reads it again', () async {
    final model = FleetModel(PoreloBackend(backend));
    addTearDown(model.dispose);
    expect(model.offers('Gate'), isTrue, reason: 'not known yet');
    daemon
      ..method('Projects', (_) => {'projects': <Object?>[]})
      ..method('List', (_) => {'tasks': <Object?>[]});
    await model.connect();
    expect(model.offers('Gate'), isTrue);
    daemon.offered = {'TaskControl'};
    await model.connect();
    expect((model.offers('Gate'), model.offers('TaskControl')), (false, true));
    expect(daemon.asked['TaskControl/Describe'], 2);
  });

  // Harm: a Porelo exchanged behind a standing connection is worked with as the one before, or a protection that could
  // not be probed in time is said to be missing for as long as the connection stands.
  test('asked anew, other protections are taken and other functions connect anew', () async {
    final model = FleetModel(PoreloBackend(backend));
    addTearDown(model.dispose);
    daemon
      ..protections = []
      ..method('Projects', (_) => {'projects': <Object?>[]})
      ..method('List', (_) => {'tasks': <Object?>[]});
    await model.connect();
    daemon.protections = ['gate'];
    await model.readCapabilities();
    expect(model.capabilities?.protections, {'gate'});
    expect(daemon.asked['TaskControl/Info'], 1);

    daemon.offered = {'TaskControl'};
    await model.readCapabilities();
    expect(model.offers('Gate'), isFalse);
    expect(daemon.asked['TaskControl/Info'], 2);

    // Asked twice at once, the later answer holds, whichever comes first.
    final first = Completer<Map<String, dynamic>>();
    var times = 0;
    daemon.method(
      'Describe',
      (_) => times++ == 0
          ? first.future
          : {
              'functions': ['TaskControl'],
              'protections': ['memory_limit'],
            },
    );
    final slow = model.readCapabilities();
    while (times == 0) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    await model.readCapabilities();
    first.complete({
      'functions': ['TaskControl'],
      'protections': <String>[],
    });
    await slow;
    expect(model.capabilities?.protections, {'memory_limit'});

    daemon.fails('Describe', 'Failed', {'message': 'not now'});
    await model.readCapabilities();
    expect((model.reachability, model.offers('Gate')), (Reachability.connected, false));
  });
}
