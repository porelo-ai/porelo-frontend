// Linux only: it serves unix sockets in a folder made private with chmod, which Windows has neither of.
@Tags(<String>['linux'])
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_block/testing.dart';
import 'package:porelo_block/trace.dart';
import 'package:porelo_frontend/src/app/block_host.dart';
import 'package:porelo_frontend/src/app/block_socket.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';

import '../features/support/world.dart';

const _service = BlockService(socket: 'porelo-planner/planner.sock');

void main() {
  late Directory runtime;
  late Machines machines;
  late Settings settings;
  late String here;
  final servers = <ServerSocket>[];

  setUp(() async {
    // A mode-700 folder of its own: the runtime directory the window reads.
    runtime = await Directory.systemTemp.createTemp('porelo-runtime-');
    await Process.run('chmod', ['700', runtime.path]);
    settings = Settings(MemorySettingsStore());
    machines = Machines(settings, reach: (machine) => FakeBackend(const []), tunnels: FakeTunnels());
    await machines.load();
    here = machines.all.firstWhere((each) => each.isThisComputer).name;
    addTearDown(machines.dispose);
    addTearDown(() async {
      for (final each in servers) {
        await each.close();
      }
      servers.clear();
      await runtime.delete(recursive: true);
    });
  });

  WindowBlockHost hostWith({ReadSocketFacts? read, int? ownUid}) {
    final host = WindowBlockHost(
      'b',
      machines: machines,
      shell: ShellModel(),
      settings: settings,
      serviceWay: LocalServiceWay(runtime.path, read: read, ownUid: ownUid),
    );
    addTearDown(host.dispose);
    return host;
  }

  /// Serves one line on each connection at [_service]'s socket, in a folder and with a mode as a service of the
  /// account keeps them.
  Future<void> serve({String folder = 'porelo-planner', int folderMode = 0x1c0, int socketMode = 0x180}) async {
    final dir = Directory('${runtime.path}/$folder')..createSync(recursive: true);
    await Process.run('chmod', [folderMode.toRadixString(8), dir.path]);
    final server = await ServerSocket.bind(
      InternetAddress('${dir.path}/planner.sock', type: InternetAddressType.unix),
      0,
    );
    servers.add(server);
    await Process.run('chmod', [socketMode.toRadixString(8), '${dir.path}/planner.sock']);
    server.listen((socket) {
      socket.write('hello\n');
      socket.close();
    });
  }

  Future<String> line(Socket socket) async {
    final text = await utf8.decodeStream(socket);
    socket.destroy();
    return text;
  }

  Matcher refusedAs(BlockConnectFailure failure, [Pattern? words]) => throwsA(
    isA<BlockConnectRefused>()
        .having((refusal) => refusal.failure, 'failure', failure)
        .having((refusal) => refusal.words, 'words', words == null ? isNotEmpty : contains(words)),
  );

  // Harm: a block that connects to this computer's service reaches nothing, or one answer for every socket it needs.
  test('a connection opens a new socket on each open, and each is answered', () async {
    await serve();
    final connection = await hostWith().connect(here, _service);
    final first = await connection.open();
    final second = await connection.open();
    expect(await line(first), 'hello\n');
    expect(await line(second), 'hello\n');
  });

  // Harm: a block's trace is sent to a collector though the machine it went to is one the person keeps out of it.
  test('a block that opens its connection tells the trace which machine it reached', () async {
    await serve();
    final kept = KeptSpans.start();
    addTearDown(kept.stop);
    final connection = await hostWith().connect(here, _service);
    await line(await Trace.run('asked', connection.open));
    expect(kept.named('asked').machines, {here});
  });

  // Harm: a service that does not run is answered with a connection, so a block takes it for reached and never offers
  // to start it.
  test('a service that is not there is refused as absent before any connection is given', () async {
    final host = hostWith();
    await expectLater(host.connect(here, _service), refusedAs(BlockConnectFailure.absent, 'planner.sock'));
    Directory('${runtime.path}/porelo-planner').createSync();
    await expectLater(host.connect(here, _service), refusedAs(BlockConnectFailure.absent, 'planner.sock'));
  });

  // Harm: a service stopped while the window is open leaves the block on a connection that never answers again.
  test('done ends once the service left, and a connect after its return is answered', () async {
    await serve();
    final host = hostWith();
    final connection = await host.connect(here, _service);
    var ended = false;
    unawaited(connection.done.then((_) => ended = true));
    await (await connection.open()).close();
    await pumpEventQueue();
    expect(ended, isFalse);
    await servers.removeLast().close();
    final left = File('${runtime.path}/porelo-planner/planner.sock');
    if (left.existsSync()) left.deleteSync();
    await expectLater(connection.open(), refusedAs(BlockConnectFailure.absent));
    await pumpEventQueue();
    expect(ended, isTrue);
    await serve();
    expect(await line(await (await host.connect(here, _service)).open()), 'hello\n');
  });

  // Harm: a way that cannot be read fails the connect itself, which a block does not take for a service to start.
  test('a way that cannot be read is told by the open, not by the connect', () async {
    await serve();
    final connection = await hostWith(read: (path) => throw StateError('not read')).connect(here, _service);
    await expectLater(connection.open(), throwsStateError);
  });

  // Harm: a stale socket is told as a missing service, so the person looks for a start that is not the fault.
  test('a socket nobody listens on is refused', () async {
    // A service that left without removing its socket: python binds it and closes it, leaving the file.
    final dir = Directory('${runtime.path}/porelo-planner')..createSync();
    await Process.run('chmod', ['700', dir.path]);
    final path = '${dir.path}/planner.sock';
    final made = await Process.run('python3', [
      '-I',
      '-c',
      'import socket,sys;s=socket.socket(socket.AF_UNIX);s.bind(sys.argv[1]);s.close()',
      path,
    ]);
    expect(made.exitCode, 0);
    await Process.run('chmod', ['600', path]);
    final connection = await hostWith().connect(here, _service);
    await expectLater(connection.open(), refusedAs(BlockConnectFailure.refused));
  });

  // Harm: a socket another account could write is trusted, and a block hands its words to a stranger.
  test('a socket of mode 666 is not proven', () async {
    await serve(socketMode: 438);
    final connection = await hostWith().connect(here, _service);
    await expectLater(connection.open(), refusedAs(BlockConnectFailure.notProven, 'planner.sock'));
  });

  // Harm: a folder others may enter lets another account swap the socket for its own.
  test('a folder of mode 755 is not proven', () async {
    await serve(folderMode: 493);
    final connection = await hostWith().connect(here, _service);
    await expectLater(connection.open(), refusedAs(BlockConnectFailure.notProven, 'porelo-planner'));
  });

  // Harm: another account's socket is trusted and a block hands its words to a stranger.
  test('a socket of another owner is not proven', () async {
    await serve();
    final read = readSocketFacts;
    final connection = await hostWith(
      read: (path) async {
        final facts = await read(path);
        return path.endsWith('.sock') && facts != null ? (uid: facts.uid + 1, mode: facts.mode, isSocket: true) : facts;
      },
    ).connect(here, _service);
    await expectLater(connection.open(), refusedAs(BlockConnectFailure.notProven, 'belongs to the account'));
  });

  // Harm: a folder of another owner lets that account swap the socket for its own.
  test('a folder of another owner is not proven', () async {
    await serve();
    final read = readSocketFacts;
    final connection = await hostWith(
      read: (path) async {
        final facts = await read(path);
        return path.endsWith('.sock') || facts == null
            ? facts
            : (uid: facts.uid + 1, mode: facts.mode, isSocket: false);
      },
    ).connect(here, _service);
    await expectLater(connection.open(), refusedAs(BlockConnectFailure.notProven, 'porelo-planner'));
  });

  // Harm: a link in the way leads a block to a socket the person never saw.
  test('a link in the path is not proven', () async {
    await serve(folder: 'real');
    Link('${runtime.path}/porelo-planner').createSync('${runtime.path}/real');
    final connection = await hostWith().connect(here, _service);
    await expectLater(connection.open(), refusedAs(BlockConnectFailure.notProven, 'symbolic link'));
  });

  // Harm: a socket that was proven once is trusted after it was swapped.
  test('the socket is proven again at each open', () async {
    await serve();
    final connection = await hostWith().connect(here, _service);
    await (await connection.open()).close();
    await Process.run('chmod', ['666', '${runtime.path}/porelo-planner/planner.sock']);
    await expectLater(connection.open(), refusedAs(BlockConnectFailure.notProven));
  });

  // Harm: a block keeps opening sockets after it let the way go.
  test('done ends on close and an open after it is unreachable', () async {
    await serve();
    final connection = await hostWith().connect(here, _service);
    var ended = false;
    unawaited(connection.done.then((_) => ended = true));
    await pumpEventQueue();
    expect(ended, isFalse);
    connection.close();
    await connection.done;
    await expectLater(connection.open(), refusedAs(BlockConnectFailure.unreachable));
  });

  // Harm: a block's way outlives the window that gave it.
  test('done ends when the window host is disposed', () async {
    await serve();
    final host = WindowBlockHost(
      'b',
      machines: machines,
      shell: ShellModel(),
      settings: settings,
      serviceWay: LocalServiceWay(runtime.path),
    );
    final connection = await host.connect(here, _service);
    host.dispose();
    await connection.done;
    await expectLater(connection.open(), refusedAs(BlockConnectFailure.unreachable));
  });

  // Harm: the window reaches a service of this computer's account for a machine that is another one.
  test('another machine is not offered', () async {
    await machines.add(const Machine(name: 'there', socketPath: '/nowhere/there.sock'));
    await expectLater(
      hostWith().connect('there', _service),
      throwsA(isA<BlockRefusal>().having((refusal) => refusal.notOffered, 'notOffered', isTrue)),
    );
  });

  // Harm: where the account has no runtime directory the window guesses a place and reaches another's socket.
  test('no runtime directory is refused in words', () async {
    final host = WindowBlockHost(
      'b',
      machines: machines,
      shell: ShellModel(),
      settings: settings,
      serviceWay: LocalServiceWay(null),
    );
    addTearDown(host.dispose);
    await expectLater(host.connect(here, _service), refusedAs(BlockConnectFailure.unreachable, 'runtime directory'));
  });

  // Harm: a page goes on with this computer's service after another machine took this computer's place.
  test('done ends once the machine left the list', () async {
    await serve();
    await machines.add(const Machine(name: 'there', socketPath: '/nowhere/there.sock'));
    final connection = await hostWith().connect(here, _service);
    await machines.forget(machines.all.firstWhere((each) => each.name == here));
    await connection.done.timeout(const Duration(seconds: 5));
    await expectLater(connection.open(), refusedAs(BlockConnectFailure.unreachable));
  });
}
