// Linux only: it stands a daemon on a unix socket, which dart:io cannot open on Windows.
@Tags(<String>['linux'])
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_wire/wire.dart';
import 'package:porelo_frontend/src/wire/backend.dart';
import 'package:porelo_frontend/src/wire/daemon_exception.dart';
import 'package:porelo_frontend/src/wire/daemon_transport.dart';

import 'support/connection_cases.dart';

/// The generated clients' calls against a peer that sends exact bytes, over its socket and through a relay's process.
void main() {
  const joins =
      'import socket,sys,threading\n'
      's=socket.socket(socket.AF_UNIX); s.connect(sys.argv[1])\n'
      'def back():\n'
      '  while True:\n'
      '    b=s.recv(65536)\n'
      '    if not b: break\n'
      '    sys.stdout.buffer.write(b); sys.stdout.buffer.flush()\n'
      '  import os; os._exit(0)\n'
      'threading.Thread(target=back,daemon=True).start()\n'
      'while True:\n'
      '  b=sys.stdin.buffer.read1(65536)\n'
      '  if not b: break\n'
      '  s.sendall(b)\n';

  for (final relayed in [false, true]) {
    group(relayed ? 'through a relay' : 'over the socket', () {
      late Directory place;
      late Stream<Peer> peers;
      late Backend backend;

      setUp(() async {
        place = Directory.systemTemp.createTempSync('wire');
        final path = '${place.path}/d.sock';
        final server = await ServerSocket.bind(InternetAddress(path, type: InternetAddressType.unix), 0);
        final open = <Socket>[];
        peers = server.map((socket) {
          open.add(socket);
          socket.done.ignore();
          return Peer(socket, socket.add, socket.destroy);
        }).asBroadcastStream();
        backend = Backend(socketPath: path, label: 'orchard', relay: relayed ? ['python3', '-c', joins, path] : null);
        addTearDown(() async {
          for (final socket in open) {
            socket.destroy();
          }
          await server.close();
          place.deleteSync(recursive: true);
        });
      });

      Caller caller({Duration within = const Duration(seconds: 10), Future<void>? abandoned}) =>
          Caller(DaemonTransport(backend, within: within, abandoned: abandoned));

      Future<Object?> once({Duration within = const Duration(seconds: 10), Future<void>? abandoned}) =>
          caller(within: within, abandoned: abandoned)
              .once<Object?>('TaskCare', 'Stop', {'task': 'a'}, (document, _) => document)
              .onError<Object>((error, _) => throw asTheWindowSaysIt(error));

      Stream<Object?> stream() => caller()
          .stream<Object?>('TaskCare', 'Watch', const {}, (document, _) => document)
          .handleError((Object error) => throw asTheWindowSaysIt(error));

      Matcher lost([DisconnectionReason? reason]) =>
          isA<Disconnected>().having((each) => each.reason, 'reason', reason ?? isNotNull);

      test('a call is answered, and its connection closed', () async {
        final arrives = peers.first;
        final answer = once();
        final peer = await arrives;
        expect(await peer.asked, startsWith('POST /TaskCare/Stop HTTP/1.1\r\n'));
        peer.say('${head(200, 'application/json', 21)}{"outcome":"STOPPED"}');
        expect(await answer, {'outcome': 'STOPPED'});
        await peer.left;
      });

      // Harm: a refusal reads as a machine that went away, or loses what it says.
      test('a refusal keeps its name and what it carries', () async {
        final arrives = peers.first;
        final refused = expectLater(
          once(),
          throwsA(
            isA<DaemonRefusal>().having((each) => each.name, 'name', 'NoSuchTask').having(
              (each) => each.parameters,
              'parameters',
              {'task': 'a'},
            ),
          ),
        );
        final peer = await arrives;
        await peer.asked;
        const said = '{"error":"NoSuchTask","parameters":{"task":"a"}}';
        peer.say('${head(404, 'application/json', said.length)}$said');
        await refused;
      });

      // Harm: any other program's error page reads as a word of the daemon.
      test('an error status without an error body is a lost connection', () async {
        final arrives = peers.first;
        final broken = expectLater(once(), throwsA(lost()));
        final peer = await arrives;
        await peer.asked;
        peer.say('${head(502, 'text/html', 3)}<p>');
        await broken;
      });

      test('a call nobody waits for any more ends at once and closes its connection', () async {
        final arrives = peers.first;
        final gone = Completer<void>();
        final ended = expectLater(once(abandoned: gone.future), throwsA(lost(DisconnectionReason.noLongerWanted)));
        final peer = await arrives;
        await peer.asked;
        gone.complete();
        await ended.timeout(const Duration(seconds: 3));
        await peer.left;
      });

      test('a stream gives each answer as it comes, two in one piece and one in two, and ends with the last', () async {
        final arrives = peers.first;
        final got = StreamIterator(stream());
        final first = got.moveNext();
        final peer = await arrives;
        expect((await peer.asked).toLowerCase(), contains('accept: text/event-stream'));
        peer.say('${head(200, 'text/event-stream')}event: more\ndata: {"n":1}\n\nevent: more\ndata: {"n":2}\n\n');
        expect(await first, isTrue);
        expect(got.current, {'n': 1});
        expect(await got.moveNext(), isTrue);
        expect(got.current, {'n': 2});
        // Cut in the middle of the letter as well.
        final whole = 'event: last\ndata: {"n":"ü"}\n\n'.codeUnits;
        final bytes = [...whole.take(24), 0xC3, 0xBC, ...whole.skip(25)];
        final next = got.moveNext();
        peer.add(bytes.sublist(0, 25));
        await Future<void>.delayed(const Duration(milliseconds: 50));
        peer.add(bytes.sublist(25));
        expect(await next, isTrue);
        expect(got.current, {'n': 'ü'});
        expect(await got.moveNext(), isFalse);
        await peer.left;
      });

      test('a refusal before the first answer and one after it both end the stream as refusals', () async {
        for (final after in [false, true]) {
          final arrives = peers.first;
          final seen = expectLater(
            stream(),
            emitsInOrder([
              if (after) {'n': 1},
              emitsError(isA<DaemonRefusal>().having((each) => each.name, 'name', 'NotAllowed')),
              emitsDone,
            ]),
          );
          final peer = await arrives;
          await peer.asked;
          const said = '{"error":"NotAllowed","parameters":{}}';
          peer.say(
            after
                ? '${head(200, 'text/event-stream')}event: more\ndata: {"n":1}\n\nevent: error\ndata: $said\n\n'
                : '${head(403, 'application/json', said.length)}$said',
          );
          await seen;
        }
      });

      // Harm: a machine that went away reads as one with nothing on it.
      test('a stream that ends without its last answer is a lost connection, in the middle of one too', () async {
        for (final rest in ['', 'event: last\ndata: {"tas']) {
          final arrives = peers.first;
          final seen = expectLater(
            stream(),
            emitsInOrder([
              {'n': 1},
              emitsError(lost()),
              emitsDone,
            ]),
          );
          final peer = await arrives;
          await peer.asked;
          peer.say('${head(200, 'text/event-stream')}event: more\ndata: {"n":1}\n\n$rest');
          await Future<void>.delayed(const Duration(milliseconds: 50));
          peer.hangUp();
          await seen;
        }
      });

      test('one answer of a stream over the bound breaks it off', () async {
        final arrives = peers.first;
        final seen = expectLater(stream(), emitsInOrder([emitsError(lost()), emitsDone]));
        final peer = await arrives;
        await peer.asked;
        peer.say('${head(200, 'text/event-stream')}event: more\ndata: "');
        for (var i = 0; i < 9; i++) {
          peer.add(List<int>.filled(1024 * 1024, 0x61));
        }
        await seen;
        await peer.left;
      });

      // Harm: a refusal with no end, called an event stream, fills the window's memory until it dies.
      test('a refusal over the bound breaks the stream off, whatever it calls itself', () async {
        final arrives = peers.first;
        final seen = expectLater(stream(), emitsInOrder([emitsError(lost()), emitsDone]));
        final peer = await arrives;
        await peer.asked;
        peer.say(head(500, 'text/event-stream'));
        for (var i = 0; i < 9; i++) {
          peer.add(List<int>.filled(1024 * 1024, 0x61));
        }
        await seen.timeout(const Duration(seconds: 10));
        await peer.left;
      });

      // Harm: leaving a quiet view hangs, and a relay's place stays taken.
      test('a stream left before anything came closes its connection at once', () async {
        final arrives = peers.first;
        final reading = stream().listen((_) {});
        final peer = await arrives;
        await peer.asked;
        await reading.cancel().timeout(const Duration(seconds: 3));
        await peer.left;
      });
    });
  }

  // Harm: a view that was left still starts an ssh of its own later.
  test('a stream left while it waits for its place starts nothing', () async {
    final asked = Completer<Future<void>?>();
    final backend = Backend(
      socketPath: '',
      label: 'orchard',
      relay: const ['porelo-test-relay'],
      admission: _Full(asked),
      startRelay: (executable, _) async => fail('$executable was started'),
    );
    final reading = Caller(DaemonTransport(backend, within: const Duration(seconds: 10)))
        .stream<Object?>('TaskCare', 'Watch', const {}, (document, _) => document)
        .listen((_) {});
    final left = await asked.future;
    await reading.cancel().timeout(const Duration(seconds: 3));
    await left!.timeout(const Duration(seconds: 3));
  });
}

/// Has no place free until the one that waits gives up.
class _Full implements RelayAdmission {
  _Full(this._asked);

  final Completer<Future<void>?> _asked;

  @override
  Future<RelayPlace?> enter(RelayUse use, {Future<void>? abandoned}) async {
    expect((use.watch, use.long), ('Watch', true));
    _asked.complete(abandoned);
    await abandoned;
    return null;
  }
}
