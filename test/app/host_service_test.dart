// Linux only: the far side is a real shell with a real unix socket on this computer.
@Tags(<String>['linux'])
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_frontend/client.dart' show RelayPlace;
import 'package:porelo_frontend/src/app/block_host.dart';
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/loopback_carrier.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/app/tunnel.dart' show TunnelState;
import 'package:porelo_host/porelo_host.dart' show HostCardSsh;

import '../features/support/world.dart';

const _key = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';

/// The host the card names, as its logins are counted.
const _host = 'alpha.example.org:22';
const _service = BlockService(socket: 'porelo-planner/planner.sock');

/// `porelo daemon connect --socket <path>` as the host has it. It ends with the shell that stands for its login, as a
/// session ends with its ssh, and once nobody reads its answer: one left behind would hold the build box's test place.
const _porelo = r'''#!/usr/bin/python3 -I
import ctypes,os,signal,socket,sys,threading
ctypes.CDLL(None).prctl(1,signal.SIGKILL)
if os.getppid()==1: sys.exit(1)
s=socket.socket(socket.AF_UNIX)
try: s.connect(os.environ['FAR']+sys.argv[4])
except OSError:
  sys.stderr.write('no service listens there'); sys.exit(69)
def back():
  while True:
    try:
      b=s.recv(65536)
      if not b: os._exit(0)
      os.write(1,b)
    except OSError: os._exit(1)
threading.Thread(target=back,daemon=True).start()
while True:
  b=os.read(0,65536)
  if not b: break
  s.sendall(b)
s.shutdown(socket.SHUT_WR)
threading.Event().wait()
''';

/// The way to a service of a host from Windows, with a shell of this computer in place of ssh and the host: it runs the
/// far command line as it is, under a folder that stands for the host's root.
void main() {
  late Directory far;
  late int uid;
  late String runtime;
  late HttpServer planner;
  late Desk before;
  late Machines machines;
  late FakeTunnels tunnels;
  late Machine card;
  late CarrierBudget budget;
  late WindowBlockHost host;
  final commands = <List<String>>[];
  final started = <Process>[];
  // What stands in for ssh's own refusal, and a program that tells another stat than the host's.
  String? refusal;

  void program(String name, String text) {
    File('${far.path}/bin/$name').writeAsStringSync(text);
    Process.runSync('chmod', ['755', '${far.path}/bin/$name']);
  }

  final awaited = <(bool Function(), Completer<void>)>[];

  void happened() => awaited.removeWhere((each) {
    if (!each.$1()) return false;
    each.$2.complete();
    return true;
  });

  /// Waits until [holds], which is asked at each start and each end of an ssh.
  Future<void> until(bool Function() holds, String what) {
    final come = Completer<void>();
    awaited.add((holds, come));
    happened();
    return come.future.timeout(const Duration(seconds: 10), onTimeout: () => fail('never came: $what'));
  }

  /// Takes every login's place of the host once those asked for before are done, so none begins until they are left.
  Future<List<RelayPlace>> noMoreLogins() async {
    final places = [for (var i = 0; i < 4; i++) (await budget.loginsOf(_host).enter(giveWay: () {}))!];
    await pumpEventQueue();
    return places;
  }

  void leaveAll(List<RelayPlace> places) {
    for (final each in places) {
      each.leave();
    }
  }

  Future<Process> ssh(String program, List<String> arguments) async {
    commands.add([program, ...arguments]);
    final environment = {'PATH': '${far.path}/bin', 'HOME': far.path, 'SHELL': '/bin/sh', 'FAR': far.path};
    final line = refusal == null ? arguments.last : "echo '$refusal' >&2; exit 255";
    // The proof reads the host's own paths; the relay's program finds its socket below the folder by itself.
    final process = line.contains('stat -c')
        ? await Process.start(
            '/bin/sh',
            ['-c', '(${line.replaceAll('/run/user', '${far.path}/run/user')}) | sed "s#${far.path}/run#/run#"'],
            environment: environment,
            includeParentEnvironment: false,
          )
        : await Process.start('/bin/sh', ['-c', line], environment: environment, includeParentEnvironment: false);
    started.add(process);
    unawaited(process.exitCode.then((_) => happened()));
    happened();
    return process;
  }

  setUp(() async {
    far = Directory.systemTemp.createTempSync('hs-');
    uid = int.parse('${Process.runSync('id', ['-u']).stdout}'.trim());
    runtime = '${far.path}/run/user/$uid';
    Directory('$runtime/porelo-planner').createSync(recursive: true);
    Process.runSync('chmod', ['700', runtime, '$runtime/porelo-planner']);
    Directory('${far.path}/bin').createSync();
    for (final each in ['env', 'id', 'stat', 'grep', 'python3', 'sed', 'sh']) {
      Link('${far.path}/bin/$each').createSync('${Process.runSync('which', [each]).stdout}'.trim());
    }
    program('porelo', _porelo);
    File('${far.path}/.profile').writeAsStringSync('echo "Welcome to the host"\nprintf "no end of line"\n');
    planner = await HttpServer.bind(
      InternetAddress('$runtime/porelo-planner/planner.sock', type: InternetAddressType.unix),
      0,
    );
    Process.runSync('chmod', ['600', '$runtime/porelo-planner/planner.sock']);
    planner.listen((request) async {
      final sent = await utf8.decodeStream(request);
      if (request.uri.path == '/events') {
        request.response
          ..bufferOutput = false
          ..write('open');
        return;
      }
      request.response.write('${request.uri} $sent ${'x' * 100000}end');
      await request.response.close();
    });
    commands.clear();
    started.clear();
    refusal = null;
    before = desk;
    desk = WindowsDesk(const {'SystemRoot': r'D:\Windows'});
    final settings = Settings(MemorySettingsStore());
    tunnels = FakeTunnels();
    machines = Machines(
      settings,
      reach: (_) => FakeBackend(const []),
      tunnels: tunnels,
      thisComputersDistribution: () async => null,
    );
    await machines.load();
    card = Machine.fromHostCard(
      HostCardSsh(
        name: 'alpha',
        address: 'alpha.example.org',
        sshPort: 22,
        hostKey: _key,
        login: 'alice',
        publicKey: _key,
      ),
      socketPath: '',
      sshConfig: r'C:\ssh\alpha.conf',
    );
    await machines.add(card);
    budget = CarrierBudget();
    host = WindowBlockHost(
      'b',
      machines: machines,
      shell: ShellModel(),
      settings: settings,
      budget: budget,
      startSsh: ssh,
    );
  });
  var ended = false;
  setUp(() => ended = false);
  tearDown(() async {
    if (!ended) host.dispose();
    // Harm: the window forgets an ssh, which stays on this computer with its session on the host. Counted after every
    // test, before anything here ends one.
    var living = started.length;
    for (final each in started) {
      unawaited(each.exitCode.then((_) => living--));
    }
    await Future.wait([for (final each in started) each.exitCode])
        .timeout(const Duration(seconds: 10), onTimeout: () => const []);
    final left = living;
    machines.dispose();
    desk = before;
    Machine.thisComputersDistribution = null;
    await planner.close(force: true);
    for (final each in started) {
      each.kill(ProcessSignal.sigkill);
    }
    far.deleteSync(recursive: true);
    expect(left, 0, reason: 'the window ended every ssh it started');
  });

  Future<BlockConnection> connect() => host.connect('alpha', _service);

  Matcher refusedAs(BlockConnectFailure failure, String words) => throwsA(
    isA<BlockConnectRefused>()
        .having((refusal) => refusal.failure, 'failure', failure)
        .having((refusal) => refusal.words, 'words', contains(words)),
  );

  Future<void> allExited() =>
      Future.wait([for (final each in started) each.exitCode])
          .timeout(const Duration(seconds: 10), onTimeout: () => fail('an ssh still runs'));

  int relays() => commands.where((each) => each.last.contains('porelo daemon connect')).length;

  Future<String> ask(Socket socket, String path, {String accept = '*/*'}) {
    socket.write('GET $path HTTP/1.1\r\nHost: localhost\r\nAccept: $accept\r\nConnection: close\r\n\r\n');
    return utf8.decodeStream(socket);
  }

  // Harm: the planner's page of a host stays empty from Windows, or shows a login profile's words as an answer.
  test('each call gets its whole answer over a login of its own, whatever the profile prints', () async {
    final connection = await connect();
    for (final path in ['/one', '/two']) {
      final answer = await ask(await connection.open(), path);
      expect(answer, startsWith('HTTP/1.1 200'));
      expect(answer, allOf(contains(path), contains('xend')));
    }
    expect(relays(), 2);
    // Windows' own folder, never the one a variable names.
    for (final command in commands) {
      expect(command.first, r'C:\Windows\System32\OpenSSH\ssh.exe');
      expect(
        command,
        containsAllInOrder([
          '-F',
          r'C:\ssh\alpha.conf',
          '-T',
          'BatchMode=yes',
          'ControlMaster=no',
          'ControlPath=none',
          '--',
          'alpha',
        ]),
      );
    }
    connection.close();
    await allExited();
  });

  // Harm: another account of the host answers in the planner's place, and is told what the person plans.
  test('a socket of another account and a link in its path are not proven, and no relay starts', () async {
    // Harm: the proof itself speaks to the socket of whoever put it there.
    File('${far.path}/bin/python3').deleteSync();
    program('python3', '#!/bin/sh\necho tried >>"\$FAR/tried"\n');
    File('${far.path}/bin/stat').deleteSync();
    program('stat', '#!/bin/sh\necho "c180 ${uid + 1} \$4"\n');
    await expectLater(connect(), refusedAs(BlockConnectFailure.notProven, 'not a folder'));
    program('stat', '#!/bin/sh\ncase "\$4" in *.sock) echo "c180 ${uid + 1} \$4";; *) echo "41c0 $uid \$4";; esac\n');
    await expectLater(connect(), refusedAs(BlockConnectFailure.notProven, 'belongs to the account ${uid + 1}'));
    File('${far.path}/bin/stat').deleteSync();
    Link('${far.path}/bin/stat').createSync('/usr/bin/stat');
    Directory('$runtime/porelo-planner').renameSync('$runtime/real');
    Link('$runtime/porelo-planner').createSync('$runtime/real');
    await expectLater(connect(), refusedAs(BlockConnectFailure.notProven, 'symbolic link'));
    expect(relays(), 0);
    expect(File('${far.path}/tried').existsSync(), isFalse, reason: 'nothing was connected to');
  });

  // Harm: a login that failed reads as a planner that is not installed, so the person is offered to install it.
  test('a failed login, a missing service and a dead socket are each said as what they are', () async {
    refusal = 'alice@alpha: Permission denied (publickey).';
    await expectLater(connect(), refusedAs(BlockConnectFailure.unreachable, 'Permission denied (publickey)'));
    refusal = null;
    await planner.close(force: true);
    final socket = File('$runtime/porelo-planner/planner.sock');
    if (socket.existsSync()) socket.deleteSync();
    await expectLater(connect(), refusedAs(BlockConnectFailure.absent, 'planner.sock is not there'));
    Process.runSync('/usr/bin/python3', [
      '-I',
      '-c',
      'import os,socket,sys;os.umask(0o177);s=socket.socket(socket.AF_UNIX);s.bind(sys.argv[1]);s.close()',
      socket.path,
    ]);
    await expectLater(connect(), refusedAs(BlockConnectFailure.refused, 'does not take a connection'));
    // Harm: a dead socket reads as one that answers where nothing could try it.
    File('${far.path}/bin/python3').deleteSync();
    // Another service's name fits the pattern the dead one's would make.
    final near = await ServerSocket.bind(
      InternetAddress('$runtime/porelo-planner/plannerXsock', type: InternetAddressType.unix),
      0,
    );
    await expectLater(connect(), refusedAs(BlockConnectFailure.unreachable, 'could not be tried'));
    await near.close();
    expect(relays(), 0);
    expect(tunnels.of(card)?.state, TunnelState.up);
  });

  // Harm: a host without python3 shows no planner though it runs.
  test('without python3 a socket the kernel lists as listened on answers', () async {
    File('${far.path}/bin/python3').deleteSync();
    expect(await ask(await (await connect()).open(), '/bare'), contains('/bare'));
  });

  // Harm: a press waits for a login each time, or relays nobody uses stay on the host after the page is closed.
  test('relays wait ready, a close ends them at once and leaves one in use, and the window ends all', () async {
    budget.ready.value = 2;
    final connection = await connect();
    var logins = await noMoreLogins();
    expect(relays(), 2, reason: 'two wait');
    // No login may begin from here on, so only one that waits ready can carry it.
    final stream = await connection.open().timeout(const Duration(seconds: 10));
    stream.write('GET /events HTTP/1.1\r\nHost: localhost\r\nAccept: text/event-stream\r\n\r\n');
    final events = StreamIterator(stream);
    expect(await events.moveNext(), isTrue);
    expect(relays(), 2);
    leaveAll(logins);
    logins = await noMoreLogins();
    expect(relays(), 3, reason: 'the one taken is followed by the next');
    leaveAll(logins);

    connection.close();
    await expectLater(connection.open(), refusedAs(BlockConnectFailure.unreachable, 'let go'));
    var running = started.length;
    for (final each in started) {
      unawaited(
        each.exitCode.then((_) {
          running--;
          happened();
        }),
      );
    }
    await until(() => running == 1, 'only the one in use is left');
    stream.write('');
    host.dispose();
    ended = true;
    await allExited();
  });

  // Harm: the page stays on a machine the person disconnected, over logins of its own.
  test('a machine let go ends its ways with every relay, and starts none', () async {
    budget.ready.value = 1;
    final connection = await connect();
    final socket = await connection.open();
    tunnels.of(card)!.state = TunnelState.down;
    // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
    tunnels.notifyListeners();
    await connection.done.timeout(const Duration(seconds: 10));
    await socket.done.timeout(const Duration(seconds: 10));
    await allExited();
    final before = commands.length;
    await expectLater(connect(), refusedAs(BlockConnectFailure.unreachable, 'is not connected'));
    expect(commands, hasLength(before));
  });

  // Harm: every open page's stream takes a place, and a press on the board waits without end.
  test('a call passes while the streams have taken all they may, and one more is told why', () async {
    budget = CarrierBudget(serviceStreams: 1);
    final small = WindowBlockHost(
      'c',
      machines: machines,
      shell: ShellModel(),
      settings: Settings(MemorySettingsStore()),
      budget: budget,
      startSsh: ssh,
    );
    addTearDown(small.dispose);
    final connection = await small.connect('alpha', _service);
    final first = await connection.open();
    first.write('GET /events HTTP/1.1\r\nHost: localhost\r\nAccept: text/event-stream\r\n\r\n');
    expect(await StreamIterator(first).moveNext(), isTrue);
    await expectLater(
      ask(await connection.open(), '/events', accept: 'text/event-stream').timeout(const Duration(seconds: 10)),
      throwsA(isA<SocketException>().having((each) => each.message, 'message', contains('as many streams'))),
    );
    expect(await ask(await connection.open(), '/call'), contains('/call'));
  });

  // Harm: a command's login comes on top of the four, and sshd refuses one of them.
  test('a command on the host waits for a login\'s place, and its own words come back', () async {
    final held = [for (var i = 0; i < 4; i++) (await budget.loginsOf(_host).enter())!];
    final running = host.run('alpha', const [
      'sh',
      '-c',
      r'echo "$XDG_RUNTIME_DIR it'
          "'"
          r's"; echo aside >&2; exit 3',
    ]);
    await pumpEventQueue();
    expect(commands, isEmpty);
    held.first.leave();
    final ran = await running;
    expect(ran.exit, 3);
    expect(ran.out, endsWith("/run/user/$uid it's\n"));
    expect(ran.err, endsWith('aside\n'));
  });

  // Harm: a command somebody asked for on a page runs on the host after the page is gone, with nobody to see it.
  test('a command that waits for its login never runs once its machine or its page is gone', () async {
    for (final (gone, leave) in <(String, void Function())>[
      (
        'the machine',
        () {
          tunnels.of(card)!.state = TunnelState.down;
          // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
          tunnels.notifyListeners();
        },
      ),
      ('the page', () => host.dispose()),
    ]) {
      final held = await noMoreLogins();
      final ran = expectLater(
        host.run('alpha', const ['sh', '-c', 'exit 0']).timeout(const Duration(seconds: 5)),
        throwsA(isA<BlockConnectRefused>()),
        reason: gone,
      );
      await pumpEventQueue();
      leave();
      await ran;
      leaveAll(held);
      await pumpEventQueue();
      expect(commands, isEmpty, reason: gone);
    }
    ended = true;
  });
}
