// Linux only: it speaks over unix sockets, which dart:io cannot open on Windows.
@Tags(<String>['linux'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/wire/daemon_connection.dart';
import 'package:porelo_frontend/src/wire/daemon_exception.dart';

import 'support/connection_cases.dart';

/// A connection over a real unix socket.
void main() {
  late Directory scratch;

  setUp(() => scratch = Directory.systemTemp.createTempSync('daemon'));
  tearDown(() => scratch.deleteSync(recursive: true));

  group('over a unix socket', () {
    connectionCases(() async {
      final path = '${scratch.path}/d.sock';
      final server = await ServerSocket.bind(InternetAddress(path, type: InternetAddressType.unix), 0);
      addTearDown(server.close);
      final arrived = server.first;
      final connection = await DaemonConnection.open(path);
      final socket = await arrived;
      addTearDown(socket.destroy);
      socket.done.ignore();
      return (connection, Peer(socket, socket.add, socket.destroy));
    });
  });

  // Harm: a daemon that ends while a call connects leaves an error nobody catches, and what asked waits for good.
  test('a connection reset while it is made is a lost one, though Dart gives it as a bare system error', () async {
    await expectLater(
      IOOverrides.runZoned(
        () => DaemonConnection.open('${scratch.path}/d.sock'),
        socketConnect: (_, _, {sourceAddress, sourcePort = 0, timeout}) =>
            Future.error(const OSError('Connection reset by peer', 104)),
      ),
      throwsA(isA<Disconnected>().having((error) => error.message, 'message', contains('Connection reset by peer'))),
    );
  });

  test('a socket with no service says so, with its path', () async {
    final absent = '${scratch.path}/absent.sock';
    await expectLater(
      DaemonConnection.open(absent),
      throwsA(
        isA<Disconnected>()
            .having((error) => error.reason, 'reason', DisconnectionReason.socketUnavailable)
            .having((error) => error.message, 'message', contains(absent)),
      ),
    );
  });
}
