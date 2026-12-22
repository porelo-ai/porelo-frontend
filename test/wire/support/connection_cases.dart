import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/wire/daemon_connection.dart';
import 'package:porelo_frontend/src/wire/daemon_exception.dart';

/// The far end of one connection, which sends exactly the bytes a test gives it.
class Peer {
  /// Constructor taking what arrives, how to send, and how to hang up.
  Peer(Stream<List<int>> incoming, this.add, this.hangUp) {
    incoming.listen(
      (bytes) {
        _said.addAll(bytes);
        if (!_asked.isCompleted && _whole(latin1.decode(_said))) _asked.complete(utf8.decode(_said));
      },
      onError: (Object _) => _leave(),
      onDone: _leave,
    );
  }

  final _said = <int>[];
  final _asked = Completer<String>();
  final _left = Completer<void>();

  /// Sends bytes as they are.
  final void Function(List<int> bytes) add;

  /// Ends the connection from this end.
  final void Function() hangUp;

  /// The whole request, once it is there.
  Future<String> get asked => _asked.future;

  /// Completes once the window left the connection.
  Future<void> get left => _left.future;

  /// Sends [text] as UTF-8.
  void say(String text) => add(utf8.encode(text));

  void _leave() => _left.isCompleted ? null : _left.complete();

  static bool _whole(String text) {
    final head = text.indexOf('\r\n\r\n');
    if (head < 0) return false;
    final length = RegExp(r'content-length: (\d+)', caseSensitive: false).firstMatch(text)?.group(1);
    return text.length - head - 4 >= int.parse(length ?? '0');
  }
}

/// The head of an answer of [length] bytes, or one without an end said, of [type].
String head(int status, String type, [int? length]) =>
    'HTTP/1.1 $status Said\r\nContent-Type: $type\r\n${length == null ? '' : 'Content-Length: $length\r\n'}\r\n';

/// What a connection does with every peer it can meet, whatever carries it: [connect] gives both its ends.
void connectionCases(Future<(DaemonConnection, Peer)> Function() connect) {
  late DaemonConnection connection;
  late Peer peer;

  setUp(() async {
    (connection, peer) = await connect();
    addTearDown(connection.close);
  });

  Future<DaemonAnswer> ask({Duration? within, bool bounded = true}) => connection.send(
    'POST',
    '/TaskControl/Info',
    headers: const {'Content-Type': 'application/json', 'Accept': 'application/json'},
    body: utf8.encode('{"a":"ü"}'),
    within: within,
    bounded: bounded,
  );

  Matcher lost([Object? saying, DisconnectionReason? reason]) => throwsA(
    isA<Disconnected>()
        .having((each) => each.message, 'message', saying ?? isNotEmpty)
        .having((each) => each.reason, 'reason', reason ?? isNotNull),
  );

  test('the request is sent as given, with nothing the HTTP client would add of its own', () async {
    unawaited(ask().then((_) {}, onError: (Object _) {}));
    final asked = await peer.asked;
    expect(asked, startsWith('POST /TaskControl/Info HTTP/1.1\r\n'));
    expect(asked, endsWith('\r\n\r\n{"a":"ü"}'));
    final names = [
      for (final line in asked.split('\r\n\r\n').first.split('\r\n').skip(1)) line.split(':').first.toLowerCase(),
    ];
    expect(names.toSet(), {'host', 'connection', 'content-type', 'accept', 'content-length'});
    expect(asked.toLowerCase(), contains('connection: close'));
  });

  test('an answer arrives whole, and its connection is closed after it', () async {
    final answer = ask();
    await peer.asked;
    peer.say('${head(200, 'application/json; charset=utf-8', 8)}{"ok":1}');
    final got = await answer;
    expect((got.status, got.contentType), (200, 'application/json'));
    expect(await utf8.decodeStream(got.body), '{"ok":1}');
    await peer.left;
  });

  // Harm: a refusal the daemon gave reads as a lost connection.
  test('an answer with another status is an answer', () async {
    final answer = ask();
    await peer.asked;
    peer.say('${head(404, 'application/json', 22)}{"error":"NoSuchTask"}');
    expect((await answer).status, 404);
  });

  // Harm: a call is sent on to wherever a wrong peer points, or a second time.
  test('a redirect is not followed', () async {
    final answer = ask();
    await peer.asked;
    peer.say('HTTP/1.1 303 Said\r\nLocation: http://example.org/\r\nContent-Length: 0\r\n\r\n');
    expect((await answer).status, 303);
  });

  // Harm: a machine that went away reads as one with nothing on it.
  test('a peer gone before its answer is a lost connection', () async {
    final answer = expectLater(ask(), lost());
    await peer.asked;
    peer.hangUp();
    await answer;
  });

  test('a peer gone in the middle of its answer is a lost connection', () async {
    final answer = ask();
    await peer.asked;
    peer.say('${head(200, 'application/json', 100)}{"tasks":[');
    final body = (await answer).body;
    final read = expectLater(utf8.decodeStream(body), lost());
    await Future<void>.delayed(const Duration(milliseconds: 50));
    peer.hangUp();
    await read;
  });

  test('a peer that speaks no HTTP is a lost connection', () async {
    final answer = expectLater(ask(), lost());
    await peer.asked;
    peer.say('{"parameters":{}}\u0000');
    await answer;
    await peer.left;
  });

  // Harm: a peer that never ends is answered with all the memory there is.
  test('an answer over the bound is broken off', () async {
    final answer = ask();
    await peer.asked;
    peer.say(head(200, 'application/json'));
    final read = expectLater((await answer).body.drain<void>(), lost(contains('8388608')));
    for (var i = 0; i < 9; i++) {
      peer.add(List<int>.filled(1024 * 1024, 0x20));
    }
    await read;
    await peer.left;
  });

  test('headers without an end are broken off', () async {
    final answer = expectLater(ask(), lost());
    await peer.asked;
    peer.say('HTTP/1.1 200 Said\r\n');
    for (var i = 0; i < 9 * 16; i++) {
      peer.say('X-$i: ${'y' * 65000}\r\n');
    }
    await answer;
    await peer.left;
  });

  // Harm: a machine that accepts and says nothing leaves the window waiting for ever.
  test('an answer that does not begin in time is a lost connection', () async {
    await expectLater(
      ask(within: const Duration(milliseconds: 200)),
      lost(contains('/TaskControl/Info'), DisconnectionReason.timedOut),
    );
    await peer.left;
  });

  test('an answer that does not end in time is one too', () async {
    final answer = ask(within: const Duration(milliseconds: 400));
    await peer.asked;
    peer.say('${head(200, 'application/json', 100)}{');
    await expectLater((await answer).body.drain<void>(), lost(isNotEmpty, DisconnectionReason.timedOut));
    await peer.left;
  });

  test('a stream gives each event as it comes, and leaving it closes the connection', () async {
    final answer = ask(bounded: false);
    await peer.asked;
    peer.say('${head(200, 'text/event-stream')}event: more\ndata: {}\n\n');
    final got = StreamController<String>();
    final reading = (await answer).body.listen((bytes) => got.add(utf8.decode(bytes)));
    final events = StreamIterator(got.stream);
    await events.moveNext();
    expect(events.current, 'event: more\ndata: {}\n\n');
    peer.say('event: more\ndata: 2\n\n');
    await events.moveNext();
    expect(events.current, 'event: more\ndata: 2\n\n');
    // At once, though nothing comes any more.
    await reading.cancel().timeout(const Duration(seconds: 2));
    await peer.left;
  });

  // Harm: a view that was left holds its connection, and a relay's place, until the machine happens to say something.
  test('a call left before its answer began ends at once', () async {
    final answer = expectLater(ask(), lost(isNotEmpty, DisconnectionReason.noLongerWanted));
    await peer.asked;
    connection.close();
    await answer.timeout(const Duration(seconds: 2));
    await peer.left;
  });
}
