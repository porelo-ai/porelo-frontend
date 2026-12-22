import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/wire/backend.dart';
import 'package:porelo_frontend/src/wire/daemon_exception.dart';

class _Abandoned implements RelayAdmission {
  @override
  Future<RelayPlace?> enter(RelayUse use, {Future<void>? abandoned}) async => null;
}

void main() {
  Matcher reason(DisconnectionReason expected) =>
      throwsA(isA<Disconnected>().having((error) => error.reason, 'reason', expected));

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
        isA<Disconnected>()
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
