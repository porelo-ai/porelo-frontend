import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_frontend/src/app/block_host.dart';
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/loopback_carrier.dart' show CarrierBudget;
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/app/wsl.dart';
import 'package:porelo_frontend/src/app/wsl_service.dart';

import '../features/support/world.dart';

const _service = BlockService(socket: 'porelo-planner/planner.sock');
const _path = '/run/user/1000/porelo-planner/planner.sock';

/// The relay's stand-in, a program of its own on Linux and Windows alike. `join <port>` joins its input and output to
/// that port as `porelo daemon connect` does to a socket: an end of the input ends only what is sent, and it ends once
/// the service closed. `hold` says one line, more than a pipe holds on its error output, and never ends; `refuse` says
/// why and ends.
const _relay = r'''
import 'dart:async';
import 'dart:io';

Future<void> main(List<String> words) async {
  switch (words.first) {
    case 'join':
      final service = await Socket.connect('127.0.0.1', int.parse(words[1]));
      unawaited(service.addStream(stdin).then((_) => service.close()).then<void>((_) {}, onError: (Object _) {}));
      await stdout.addStream(service);
      await stdout.flush();
      exit(0);
    case 'hold':
      stderr.write('y' * 200000);
      stdout.write('hi');
      await stdout.flush();
      await Future<void>.delayed(const Duration(minutes: 10));
    case 'refuse':
      stderr.write('no service listens there');
      await stderr.flush();
      exit(69);
  }
}
''';

/// The Dart program of the Flutter SDK that runs this test.
final _dart =
    '${Platform.resolvedExecutable.replaceAll(r'\', '/').split('/bin/cache/').first}/bin/cache/dart-sdk/bin/dart';

void main() {
  late Directory place;
  late HttpServer planner;
  late Desk previous;
  late Machines machines;
  late WindowBlockHost host;

  // The distribution as `wsl.exe` shows it, and what was asked of it and started in it.
  var running = true;
  late CarrierBudget budget;
  var uid = '1000\n';
  late Map<String, String> facts;
  final called = <String>[];
  final relays = <Process>[];
  late List<String> relay;
  // What a relay's start waits for.
  Future<void>? mayStart;
  final awaited = <(bool Function(), Completer<void>)>[];

  void happened() => awaited.removeWhere((each) {
    if (!each.$1()) return false;
    each.$2.complete();
    return true;
  });

  /// Waits until [holds], which is asked at each start of a relay and each question to the distribution.
  Future<void> until(bool Function() holds, String what) {
    final come = Completer<void>();
    awaited.add((holds, come));
    happened();
    return come.future.timeout(const Duration(seconds: 10), onTimeout: () => fail('never came: $what'));
  }

  setUp(() async {
    place = Directory.systemTemp.createTempSync('porelo-wsl-');
    planner = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    File('${place.path}/relay.dart').writeAsStringSync(_relay);
    planner.listen((request) async {
      final sent = await utf8.decodeStream(request);
      request.response.write('${request.method} ${request.uri} $sent ${'x' * 300000}end');
      await request.response.close();
    });
    running = true;
    mayStart = null;
    budget = CarrierBudget();
    uid = '1000\n';
    facts = {'/run/user/1000': '41c0 1000', '/run/user/1000/porelo-planner': '41c0 1000', _path: 'c180 1000'};
    called.clear();
    relays.clear();
    relay = ['join', '${planner.port}'];

    Future<({int code, List<int> printed})> wsl(List<String> arguments) async {
      called.add(arguments.join(' '));
      happened();
      final text = switch (arguments) {
        ['-l', '-q'] => 'Ubuntu\r\n',
        ['-l', '--running', '-q'] => running ? 'Ubuntu\r\n' : '',
        ['-l', '-v'] => '  NAME STATE VERSION\r\n* Ubuntu Running 2\r\n',
        ['-d', 'Ubuntu', '--exec', 'id', '-u'] => uid,
        ['-d', 'Ubuntu', '--exec', 'stat', '-c', '%f %u %n', '--', ...final paths] => [
          for (final each in paths) facts[each] == null ? "stat: '$each'?\n" : '${facts[each]} $each\n',
        ].join(),
        _ => throw StateError('not expected: $arguments'),
      };
      return (code: 0, printed: utf8.encode(text));
    }

    previous = desk;
    desk = WindowsDesk(const {});
    final settings = Settings(MemorySettingsStore());
    machines = Machines(
      settings,
      reach: (_) => FakeBackend(const []),
      tunnels: FakeTunnels(),
      thisComputersDistribution: () async => 'Ubuntu',
    );
    await machines.load();
    host = WindowBlockHost(
      'b',
      machines: machines,
      shell: ShellModel(),
      settings: settings,
      wslWay: (distribution, _) => WslServiceWay(
        distribution,
        budget: budget,
        wsl: Wsl(run: wsl),
        start: (program, arguments) async {
          called.add('$program ${arguments.join(' ')}');
          await mayStart;
          final started = await Process.start(_dart, ['${place.path}/relay.dart', ...relay]);
          relays.add(started);
          happened();
          return started;
        },
      ),
    );
  });
  var ended = false;
  setUp(() => ended = false);
  tearDown(() async {
    if (!ended) host.dispose();
    machines.dispose();
    desk = previous;
    Machine.thisComputersDistribution = null;
    await planner.close(force: true);
    for (final each in relays) {
      each.kill(ProcessSignal.sigkill);
    }
    place.deleteSync(recursive: true);
  });

  Future<BlockConnection> connect() => host.connect(machines.current.name, _service);

  HttpClient clientOn(BlockConnection connection) {
    final client = HttpClient()
      ..findProxy = ((_) => 'DIRECT')
      ..connectionFactory = ((_, _, _) async => ConnectionTask.fromSocket(connection.open()..ignore(), () {}));
    addTearDown(() => client.close(force: true));
    return client;
  }

  Matcher refusedAs(BlockConnectFailure failure, String words) => throwsA(
    isA<BlockConnectRefused>()
        .having((refusal) => refusal.failure, 'failure', failure)
        .having((refusal) => refusal.words, 'words', contains(words)),
  );

  Future<void> allExited() =>
      Future.wait([for (final each in relays) each.exitCode])
          .timeout(const Duration(seconds: 10), onTimeout: () => fail('a relay still runs'));

  // Harm: the planner's page hangs, or shows half an answer.
  test('a client gets its whole answers through the relay, each on one of its own', () async {
    final client = clientOn(await connect());
    for (final path in ['/one', '/two']) {
      final request = await client.postUrl(Uri.parse('http://localhost$path'));
      request.persistentConnection = false;
      request.write('sent');
      final answer = await utf8.decodeStream(await request.close());
      expect(answer, startsWith('POST $path sent x'));
      expect(answer, endsWith('xend'));
    }
    expect(called.where((each) => each.startsWith('wsl.exe')), [
      for (var i = 0; i < 2; i++) 'wsl.exe -d Ubuntu --exec porelo daemon connect --socket $_path',
    ]);
    await allExited();
  });

  // Harm: another account of the distribution answers in the planner's place, and is told what the person plans.
  for (final (what, path, fact, words) in const [
    ('a socket of another account', _path, 'c180 1001', 'belongs to the account 1001'),
    ('a socket others may open', _path, 'c1b6 1000', 'permissions 666'),
    ('a link in place of the socket', _path, 'a1ff 1000', 'symbolic link'),
    ('a file in place of the socket', _path, '8180 1000', 'not a socket'),
    ('a folder of another account', '/run/user/1000/porelo-planner', '41c0 1001', 'belongs to the account 1001'),
    ('a folder others may enter', '/run/user/1000/porelo-planner', '41ed 1000', 'permissions 755'),
    ('a runtime directory of another account', '/run/user/1000', '41c0 0', 'belongs to the account 0'),
    ('a runtime directory others may write', '/run/user/1000', '43ff 1000', 'written by other accounts'),
    ('a link in place of the runtime directory', '/run/user/1000', 'a1ff 1000', 'symbolic link'),
  ]) {
    test('$what is not proven, and no relay starts', () async {
      facts[path] = fact;
      await expectLater((await connect()).open(), refusedAs(BlockConnectFailure.notProven, words));
      expect(relays, isEmpty);
    });
  }

  // Harm: a planner that is not installed reads as a fault of the way, so the person is never offered to install it;
  // and the other way round.
  test('a service that is not there is absent, a missing runtime directory or account is unreachable', () async {
    facts.remove(_path);
    await expectLater(connect(), refusedAs(BlockConnectFailure.absent, 'planner.sock is not there'));
    facts.remove('/run/user/1000/porelo-planner');
    await expectLater(connect(), refusedAs(BlockConnectFailure.absent, 'porelo-planner is not there'));
    facts.clear();
    await expectLater((await connect()).open(), refusedAs(BlockConnectFailure.unreachable, 'no runtime directory'));
    expect(relays, isEmpty);
  });

  test('an account the distribution does not name as a number is none', () async {
    uid = 'id: cannot find\n';
    await expectLater((await connect()).open(), refusedAs(BlockConnectFailure.unreachable, 'which account'));
  });

  // Harm: a look at the Board starts a distribution the person stopped, with its memory and its processors.
  test('nothing is called in a distribution that does not run, before or after it was reached', () async {
    running = false;
    await expectLater((await connect()).open(), refusedAs(BlockConnectFailure.unreachable, 'Ubuntu is stopped'));
    expect(called.where((each) => each.contains('--exec')), isEmpty);

    running = true;
    final connection = await connect();
    await utf8.decodeStream(await (await clientOn(connection).getUrl(Uri.parse('http://localhost/'))).close());
    running = false;
    called.clear();
    await expectLater(connection.open(), refusedAs(BlockConnectFailure.unreachable, 'Ubuntu is stopped'));
    await expectLater(
      host.run(machines.current.name, const ['echo', 'marker']),
      refusedAs(BlockConnectFailure.unreachable, 'Ubuntu is stopped'),
    );
    await expectLater(
      host.terminal(machines.current.name),
      refusedAs(BlockConnectFailure.unreachable, 'Ubuntu is stopped'),
    );
    expect(called.where((each) => each.contains('--exec')), isEmpty);
  });

  // Harm: after a change of the distribution's account, its root reads the planner's answers from another account.
  test('a proof made for one account is not used for the next', () async {
    final connection = await connect();
    (await connection.open()).destroy();
    running = false;
    await expectLater(connection.open(), refusedAs(BlockConnectFailure.unreachable, 'Ubuntu is stopped'));
    running = true;
    uid = '0\n';
    await expectLater(
      connection.open(),
      refusedAs(BlockConnectFailure.unreachable, 'no runtime directory /run/user/0'),
    );
    expect(relays, hasLength(1));
  });

  // Harm: the end of an answer is lost where the sender has ended or the reader waited.
  test('an answer that comes after the sending ended arrives whole, also to a reader that paused', () async {
    final socket = await (await connect()).open();
    socket.write('GET /late HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n');
    await socket.close();
    final read = <int>[];
    final ended = Completer<void>();
    late final StreamSubscription<List<int>> reading;
    reading = socket.listen((bytes) {
      read.addAll(bytes);
      reading.pause(Future<void>.delayed(const Duration(milliseconds: 1)));
    }, onDone: ended.complete);
    await ended.future.timeout(const Duration(seconds: 20));
    expect(utf8.decode(read), contains('GET /late'));
    expect('x'.allMatches(utf8.decode(read)).length, greaterThanOrEqualTo(300000));
    // Gone, it takes what is still written as a socket does, with no fault.
    socket.add(const [1]);
    socket.write('more');
    await socket.close();
  });

  // Harm: a relay left behind keeps the distribution awake, and one more with every answer given up.
  test('a relay ends with its socket, and every one with the window', () async {
    // It neither reads nor ends by itself, and says more than a pipe holds.
    relay = ['hold'];
    final connection = await connect();
    final first = await connection.open();
    expect(utf8.decode(await first.first), 'hi');
    await relays.single.exitCode.timeout(const Duration(seconds: 10));

    final second = await connection.open();
    final third = await connection.open();
    second.destroy();
    await second.done;
    connection.close();
    await expectLater(connection.open(), refusedAs(BlockConnectFailure.unreachable, 'let go'));
    host.dispose();
    ended = true;
    await third.done.timeout(const Duration(seconds: 10));
    await allExited();
  });

  test('a way let go while it was asked starts no relay', () async {
    final connection = await connect();
    final opening = connection.open();
    connection.close();
    await expectLater(opening, refusedAs(BlockConnectFailure.unreachable, 'let go'));
    expect(relays, isEmpty);
  });

  // Harm: every press in WSL waits for the start of a relay, or one that waits ready starts a stopped distribution or
  // stays behind the page.
  test('relays wait ready while the page holds its way, and none is started in a stopped distribution', () async {
    budget.ready.value = 2;
    final connection = await connect();
    await until(() => relays.length == 2, 'two relays wait');
    await pumpEventQueue();
    // None may start from here on, so only one that waits ready can answer.
    final starts = Completer<void>();
    mayStart = starts.future;
    final socket = await connection.open().timeout(const Duration(seconds: 10));
    socket.write('GET /ready HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n');
    expect(await utf8.decodeStream(socket), contains('GET /ready'));
    expect(relays, hasLength(2));
    starts.complete();
    await until(() => relays.length == 3, 'the one taken is followed by the next');
    await pumpEventQueue();

    running = false;
    called.clear();
    (await connection.open()).destroy();
    await until(() => called.contains('-l --running -q'), 'the distribution is asked before the next one');
    await pumpEventQueue();
    expect(called.where((each) => each.contains('--exec')), isEmpty);
    connection.close();
    await allExited();
  });

  // Harm: a planner that stopped leaves the page on a way that never answers, with no word of why.
  test('a relay without an answer says its words, and a service gone since ends the way', () async {
    relay = ['refuse'];
    final connection = await connect();
    await expectLater(
      (await connection.open()).toList(),
      throwsA(isA<SocketException>().having((each) => each.message, 'message', 'no service listens there')),
    );
    // The way is proven again after it, and holds.
    await pumpEventQueue();
    facts.remove(_path);
    await expectLater((await connection.open()).toList(), throwsA(isA<SocketException>()));
    await connection.done.timeout(const Duration(seconds: 10));
  });

  // Harm: a command meant for the distribution runs on Windows, or reaches another user service than the person's.
  test('a command and a terminal run in the distribution, with the account\'s runtime directory', () async {
    final ran = <String>[];
    host.runProgram = (program, arguments, {inDirectory, environment = const {}, input}) async {
      ran.add([program, ...arguments].join('|'));
      return (code: 0, out: 'marker\n', err: '');
    };
    final answer = await host.run(machines.current.name, const ['echo', r'a b"c\d']);
    expect(answer.out, 'marker\n');
    expect(ran, [r'wsl.exe|-d|Ubuntu|--exec|env|XDG_RUNTIME_DIR=/run/user/1000|echo|a b"c\d']);
    for (final none in ['-S', 'LD_PRELOAD=x', '']) {
      await expectLater(
        host.run(machines.current.name, [none, 'marker']),
        throwsA(isA<BlockRefusal>().having((refusal) => refusal.name, 'name', 'NoProgram')),
      );
    }
    expect(ran, hasLength(1));

    final frame = _Terminals();
    host.frame = frame;
    await host.terminal(machines.current.name, typedLine: 'echo marker');
    expect(frame.opened.single.take(7), [
      'wsl.exe',
      '-d',
      'Ubuntu',
      '--exec',
      'env',
      'XDG_RUNTIME_DIR=/run/user/1000',
      'sh',
    ]);
    expect(frame.typed, ['echo marker']);
  });
}

class _Terminals implements BlockFrame {
  final opened = <List<String>>[];
  final typed = <String?>[];

  @override
  Future<void> terminalOn(
    Machine machine,
    List<String> command,
    String? typedLine, {
    String? title,
    String? explanation,
  }) async {
    opened.add(command);
    typed.add(typedLine);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
