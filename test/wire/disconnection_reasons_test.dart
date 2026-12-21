import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/wire/backend.dart';
import 'package:porelo_frontend/src/wire/varlink_connection.dart';
import 'package:porelo_frontend/src/wire/varlink_exception.dart';

class _Abandoned implements RelayAdmission {
  @override
  Future<RelayPlace?> enter(RelayUse use, {Future<void>? abandoned}) async => null;
}

void main() {
  Matcher reason(DisconnectionReason expected) =>
      throwsA(isA<VarlinkDisconnected>().having((error) => error.reason, 'reason', expected));

  // Harm: classifying by diagnostic text leaks OS errors or misreports why a connection ended.
  test('a call without an answer carries a timeout reason', () async {
    final incoming = StreamController<List<int>>();
    final outgoing = StreamController<List<int>>();
    outgoing.stream.listen((_) {});
    final connection = VarlinkConnection.over(incoming: incoming.stream, outgoing: outgoing.sink, destroy: () {});
    addTearDown(() async {
      await connection.close();
      await incoming.close();
      await outgoing.close();
    });
    await expectLater(
      connection.call('org.varlink.service.GetInfo', const {}, const Duration(milliseconds: 10)),
      reason(DisconnectionReason.timedOut),
    );
  });

  for (final (label, error) in <(String, Object?)>[
    ('a closed stream', null),
    ('a failed stream', const SocketException('Connection reset by peer')),
  ]) {
    test('$label carries a closed connection reason', () async {
      final incoming = StreamController<List<int>>();
      final outgoing = StreamController<List<int>>();
      outgoing.stream.listen((_) {});
      final connection = VarlinkConnection.over(incoming: incoming.stream, outgoing: outgoing.sink, destroy: () {});
      final checked = expectLater(
        connection.call('org.varlink.service.GetInfo'),
        reason(DisconnectionReason.connectionClosed),
      );
      if (error != null) incoming.addError(error);
      await incoming.close();
      await checked;
      await connection.close();
      await outgoing.close();
    });
  }

  test('a relay that cannot start carries its own reason and keeps the diagnostic', () async {
    final backend = Backend(
      socketPath: '',
      label: 'orchard',
      relay: const ['porelo-test-relay'],
      startRelay: (executable, arguments) async => throw ProcessException(executable, arguments, 'test refusal'),
    );
    await expectLater(
      backend.open(),
      throwsA(
        isA<VarlinkDisconnected>()
            .having((error) => error.reason, 'reason', DisconnectionReason.relayNotStarted)
            .having((error) => error.message, 'diagnostic', contains('test refusal')),
      ),
    );
  });

  test('an abandoned relay carries a no longer wanted reason and starts nothing', () async {
    var started = false;
    final backend = Backend(
      socketPath: '',
      label: 'orchard',
      relay: const ['porelo-test-relay'],
      admission: _Abandoned(),
      startRelay: (executable, arguments) async {
        started = true;
        throw ProcessException(executable, arguments, 'must not start');
      },
    );
    await expectLater(backend.open(), reason(DisconnectionReason.noLongerWanted));
    expect(started, isFalse);
  });

  test('a backend unavailable by setup carries the supplied words', () async {
    const backend = Backend(socketPath: '', label: 'orchard', notReachable: 'This transport is unavailable.');
    await expectLater(backend.open(), reason(DisconnectionReason.setupRefused));
  });
}
