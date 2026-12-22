import 'dart:async';
import 'dart:io' show IOSink;

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/wire/daemon_connection.dart';
import 'package:porelo_frontend/src/wire/daemon_exception.dart';

import 'support/connection_cases.dart';

/// A connection over a pair of byte streams, as a relay's standard input and output are; runs on every system.
void main() {
  // The binding puts a client in place of the HTTP client that answers 400 to everything: the way to a daemon must
  // not be it.
  TestWidgetsFlutterBinding.ensureInitialized();

  (DaemonConnection, Peer) joined({Future<Disconnected> Function()? whyEnded}) {
    final toWindow = StreamController<List<int>>();
    final toPeer = StreamController<List<int>>();
    void end() {
      if (!toWindow.isClosed) unawaited(toWindow.close());
      if (!toPeer.isClosed) unawaited(toPeer.close());
    }

    return (
      DaemonConnection.over(incoming: toWindow.stream, outgoing: IOSink(toPeer.sink), destroy: end, whyEnded: whyEnded),
      Peer(toPeer.stream, (bytes) => toWindow.isClosed ? null : toWindow.add(bytes), end),
    );
  }

  group('over a pair of byte streams', () => connectionCases(() async => joined()));

  // Harm: the person reads that a connection closed, and not that ssh was refused.
  for (final (moment, said) in const [('before', ''), ('in the middle of', '{"a":')]) {
    test('what carried it says why it ended $moment the answer', () async {
      final (connection, peer) = joined(whyEnded: () async => const Disconnected('Permission denied (publickey).'));
      addTearDown(connection.close);
      final whole = connection.send('POST', '/TaskControl/Info').then((answer) => answer.body.drain<void>());
      final ended = expectLater(
        whole,
        throwsA(isA<Disconnected>().having((each) => each.message, 'message', 'Permission denied (publickey).')),
      );
      await peer.asked;
      if (said.isNotEmpty) peer.say('${head(200, 'application/json', 100)}$said');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      peer.hangUp();
      await ended;
    });
  }
}
