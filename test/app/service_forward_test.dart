@Tags(['linux'])
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_frontend/src/app/ending_signals.dart' show letGoTogether;
import 'package:porelo_frontend/src/app/login_forward.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/service_forward.dart';
import 'package:porelo_host/porelo_host.dart' show HostCardSsh;

const _cardKey = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';

const _service = BlockService(socket: 'porelo-planner/planner.sock');

void main() {
  late Directory where;
  late Machine card;
  late Process master;
  late List<List<String>> commands;
  late List<List<String>> asked;
  late ServerSocket service;
  late int answered;
  late List<int>? answer;
  late int farAnswer;
  late Completer<void> dropped;
  final startedBefore = startLoginForward;
  final masterBefore = cardMaster;
  final askBefore = askTheMachine;

  setUp(() async {
    where = Directory.systemTemp.createTempSync('sf-');
    // A folder of the account alone, as its runtime directory is: the window removes a socket only from such a one.
    Process.runSync('chmod', ['700', where.path]);
    card = Machine.fromHostCard(
      HostCardSsh(
        name: 'alpha',
        address: 'alpha.example.org',
        sshPort: 22,
        hostKey: _cardKey,
        login: 'alice',
        publicKey: _cardKey,
      ),
      socketPath: '${where.path}/d',
      sshConfig: '${where.path}/ssh/alpha.conf',
    );
    commands = [];
    asked = [];
    answered = 0;
    answer = null;
    farAnswer = 0;
    dropped = Completer<void>();
    // The service on the machine, here a socket of the test: each connection is answered with its number. The window's
    // proof that the master made its socket connects once and closes at once; that one's answer finds nobody.
    service = await ServerSocket.bind(InternetAddress('${where.path}/far', type: InternetAddressType.unix), 0);
    service.listen((connection) {
      answered++;
      connection.add(answer ?? utf8.encode('hello $answered\n'));
      connection.listen((_) {}, onError: (Object _) {});
      unawaited(connection.close().then((_) {}, onError: (Object _) {}));
    });
    // The card's master as this window started it: on a forward it binds the socket named here and relays each
    // connection to the service; on a cancel it lets go of it.
    master = await Process.start('python3', [
      '-c',
      'import socket,sys,threading,time,os,signal\n'
          'os.umask(0o177)\n'
          'held=[]\n'
          'def pipe(a,b):\n'
          '  try:\n'
          '    while True:\n'
          '      d=a.recv(4096)\n'
          '      if not d: break\n'
          '      b.sendall(d)\n'
          '  except OSError: pass\n'
          '  for s in (a,b):\n'
          '    try: s.shutdown(socket.SHUT_RDWR)\n'
          '    except OSError: pass\n'
          'def relay(c):\n'
          '  f=socket.socket(socket.AF_UNIX)\n'
          '  try: f.connect(sys.argv[2])\n'
          '  except OSError:\n'
          '    c.close(); return\n'
          '  threading.Thread(target=pipe,args=(c,f),daemon=True).start()\n'
          '  threading.Thread(target=pipe,args=(f,c),daemon=True).start()\n'
          'def serve(s):\n'
          '  try:\n'
          '    while True:\n'
          '      c,_=s.accept(); relay(c)\n'
          '  except OSError: pass\n'
          'def forward(*_):\n'
          '  s=socket.socket(socket.AF_UNIX); s.bind(open(sys.argv[1]).read()); s.listen(8); held.append(s)\n'
          '  threading.Thread(target=serve,args=(s,),daemon=True).start()\n'
          'def cancel(*_):\n'
          '  for s in held:\n'
          '    try: s.shutdown(socket.SHUT_RDWR)\n'
          '    except OSError: pass\n'
          '    s.close()\n'
          '  held.clear()\n'
          'signal.signal(signal.SIGUSR1,forward)\n'
          'signal.signal(signal.SIGUSR2,cancel)\n'
          'print("ready",flush=True)\n'
          'while True: time.sleep(1)\n',
      '${where.path}/asked',
      '${where.path}/far',
    ]);
    await master.stdout.transform(utf8.decoder).firstWhere((line) => line.contains('ready'));
    cardMaster = (control) => control == card.hostCard!.controlSocket(card.sshConfig) ? master.pid : null;
    startLoginForward = (command) {
      commands.add(command);
      final operation = command[command.indexOf('-O') + 1];
      if (operation == 'forward') {
        File('${where.path}/asked').writeAsStringSync(command[command.indexOf('-L') + 1].split(':').first);
        master.kill(ProcessSignal.sigusr1);
      } else if (operation == 'cancel') {
        master.kill(ProcessSignal.sigusr2);
      }
      return Process.start('true', const []);
    };
    askTheMachine = (command, limit) async {
      asked.add(command);
      return ProcessResult(0, farAnswer, '', '');
    };
  });

  tearDown(() async {
    if (!dropped.isCompleted) dropped.complete();
    await pumpEventQueue();
    startLoginForward = startedBefore;
    cardMaster = masterBefore;
    askTheMachine = askBefore;
    master.kill(ProcessSignal.sigkill);
    await master.exitCode;
    await service.close();
    where.deleteSync(recursive: true);
  });

  Future<void> until(bool Function() holds) async {
    for (var tries = 0; tries < 100 && !holds(); tries++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(holds(), isTrue);
  }

  List<List<String>> told(String operation) =>
      commands.where((each) => each[each.indexOf('-O') + 1] == operation).toList();

  Future<String> readOne(BlockConnection connection) async {
    final socket = await connection.open();
    final said = await utf8.decoder.bind(socket).join().timeout(const Duration(seconds: 5));
    socket.destroy();
    return said;
  }

  // Harm: a block reads another account's service, or a service of this computer, in place of the machine's.
  test("a service is forwarded by the card's master to the socket in the far account's runtime directory", () async {
    final connection = await forwardService(card, _service, uid: 1006, dropped: dropped.future);

    final forward = commands.single;
    expect(forward.sublist(forward.indexOf('-O'), forward.indexOf('-O') + 2), ['-O', 'forward']);
    expect(forward[forward.indexOf('-L') + 1], endsWith(':/run/user/1006/porelo-planner/planner.sock'));
    expect(forward[forward.indexOf('-L') + 1], startsWith('${where.path}/s-'));
    expect(asked.single.last, startsWith("sh -c '"));
    expect(asked.single.last, endsWith(" sh '/run/user/1006/porelo-planner/planner.sock'"));
    expect(asked.single, containsAllInOrder(['-F', card.sshConfig]));
    expect((connection.machine, connection.service), ('alpha', _service));
  });

  // Harm: a block reads a refusal of its service cut short, and takes a part of it for the whole.
  for (final status in ['404 Not Found', '403 Forbidden', '409 Conflict', '410 Gone']) {
    test('an answer $status of the service is read whole, byte for byte', () async {
      final body = List<int>.generate(256 * 1024, (index) => index * 7 % 251);
      final head = utf8.encode('HTTP/1.1 $status\r\nContent-Length: ${body.length}\r\nConnection: close\r\n\r\n');
      answer = [...head, ...body];
      final connection = await forwardService(card, _service, uid: 1006, dropped: dropped.future);
      final socket = await connection.open();
      final read = await socket.fold(<int>[], (all, chunk) => all..addAll(chunk)).timeout(const Duration(seconds: 10));
      socket.destroy();
      expect(read.length, answer!.length);
      expect(read, answer);
    });
  }

  // Harm: two calls of a block share one socket and read each other's answers.
  test('one connection opens a socket for each call, each answered', () async {
    final connection = await forwardService(card, _service, uid: 1006, dropped: dropped.future);

    final first = await readOne(connection);
    final second = await readOne(connection);
    expect(first, matches(RegExp(r'^hello \d+\n$')));
    expect(second, matches(RegExp(r'^hello \d+\n$')));
    expect(second, isNot(first), reason: 'two calls, two connections to the service');
  });

  // Harm: a block's connection outlives the machine's, and its sockets reach whatever comes at the path next.
  test("a dropped machine's connection ends done, opens nothing more, and lets the forward go", () async {
    final connection = await forwardService(card, _service, uid: 1006, dropped: dropped.future);
    var ended = false;
    unawaited(connection.done.then((_) => ended = true));

    dropped.complete();
    await pumpEventQueue();

    expect(ended, isTrue);
    await expectLater(
      connection.open(),
      throwsA(isA<BlockConnectRefused>().having((each) => each.failure, 'failure', BlockConnectFailure.unreachable)),
    );
    await until(() => told('cancel').isNotEmpty);
  });

  // Harm: a window that exits right after its connections leaves the sockets of their services behind.
  test('once the window let go, no socket of a service is left', () async {
    await forwardService(card, _service, uid: 1006, dropped: dropped.future);
    final local = serviceForwardSocket(card, farServiceSocket(1006, _service));
    expect(FileSystemEntity.typeSync(local), FileSystemEntityType.unixDomainSock);

    dropped.complete();
    await letGoTogether([letGoOfTheForwards, letGoOfTheServiceForwards]);

    expect(FileSystemEntity.typeSync(local), FileSystemEntityType.notFound);
  });

  // Harm: a window that is told to close and stays, because the master does not answer the cancel.
  test('a cancel that hangs holds the end no longer than its bound', () async {
    final answers = startLoginForward;
    final hanging = await Process.start('sleep', ['30']);
    var cancelled = false;
    startLoginForward = (command) {
      if (!command.contains('cancel')) return answers(command);
      cancelled = true;
      return Future.value(hanging);
    };
    await forwardService(card, _service, uid: 1006, dropped: dropped.future);
    addTearDown(() async {
      hanging.kill();
      await hanging.exitCode;
    });
    final took = Stopwatch()..start();

    await letGoTogether([letGoOfTheServiceForwards], within: const Duration(milliseconds: 300));

    expect(cancelled, isTrue);
    expect(took.elapsed, lessThan(const Duration(seconds: 5)));
  });

  // Harm: the forward is left on the master after the block's last connection ended, or ends while another uses it.
  test('two connections share one forward, which goes with the last close, and its socket here with it', () async {
    final first = await forwardService(card, _service, uid: 1006, dropped: dropped.future);
    final second = await forwardService(card, _service, uid: 1006, dropped: dropped.future);
    final path = commands.single[commands.single.indexOf('-L') + 1].split(':').first;
    expect(told('forward'), hasLength(1));

    first.close();
    await pumpEventQueue();
    expect(told('cancel'), isEmpty, reason: 'the second still uses it');
    expect(await readOne(second), matches(RegExp(r'^hello \d+\n$')));

    second.close();
    await until(() => told('cancel').length == 1);
    await until(() => FileSystemEntity.typeSync(path, followLinks: false) == FileSystemEntityType.notFound);
  });

  // Harm: two blocks connecting at once to one service find each other's forward half made, and one is refused.
  test('two connects at once share one forward, and a connect right after the last close gets one anew', () async {
    final both = await Future.wait([
      forwardService(card, _service, uid: 1006, dropped: dropped.future),
      forwardService(card, _service, uid: 1006, dropped: dropped.future),
    ]);
    expect(told('forward'), hasLength(1));
    for (final each in both) {
      expect(await readOne(each), matches(RegExp(r'^hello \d+\n$')));
      each.close();
    }
    final again = await forwardService(card, _service, uid: 1006, dropped: dropped.future);
    expect(told('forward'), hasLength(2));
    expect(told('cancel'), hasLength(1), reason: 'the cancel came before the new forward');
    expect(commands.indexOf(told('cancel').single), lessThan(commands.indexOf(told('forward').last)));
    expect(await readOne(again), matches(RegExp(r'^hello \d+\n$')));
  });

  // Harm: one block's machine connection ending, or one window host going, ends another's connection over the shared
  // forward.
  test("one connection's drop ends it alone; the forward stays for the other", () async {
    final mine = Completer<void>();
    final first = await forwardService(card, _service, uid: 1006, dropped: mine.future);
    final second = await forwardService(card, _service, uid: 1006, dropped: dropped.future);
    var secondEnded = false;
    unawaited(second.done.then((_) => secondEnded = true));

    mine.complete();
    await first.done;
    await pumpEventQueue();

    expect(secondEnded, isFalse);
    expect(told('cancel'), isEmpty);
    expect(await readOne(second), matches(RegExp(r'^hello \d+\n$')));
  });

  // Harm: a caller that skipped the window's check forwards to a socket outside the runtime directory.
  test('a service leaving the runtime directory is wrong use here too, and nothing is asked', () async {
    await expectLater(
      forwardService(card, const BlockService(socket: '../../../tmp/other.sock'), uid: 1006, dropped: dropped.future),
      throwsA(isA<BlockConnectRefused>().having((each) => each.failure, 'failure', BlockConnectFailure.wrongUse)),
    );
    expect([...commands, ...asked], isEmpty);
  });

  // Harm: a machine let go while it was asked still gets a forward, which a block then holds on to.
  test('a machine let go while it is asked is unreachable, and nothing is forwarded', () async {
    askTheMachine = (command, limit) async {
      asked.add(command);
      dropped.complete();
      return ProcessResult(0, 0, '', '');
    };

    await expectLater(
      forwardService(card, _service, uid: 1006, dropped: dropped.future),
      throwsA(isA<BlockConnectRefused>().having((each) => each.failure, 'failure', BlockConnectFailure.unreachable)),
    );
    expect(told('forward'), isEmpty);
  });

  // Harm: an absent service read as one that does not answer, or as a machine that cannot be reached.
  test('a service whose socket is not there is absent, and nothing is forwarded', () async {
    farAnswer = 1;

    await expectLater(
      forwardService(card, _service, uid: 1006, dropped: dropped.future),
      throwsA(
        isA<BlockConnectRefused>()
            .having((each) => each.failure, 'failure', BlockConnectFailure.absent)
            .having((each) => each.words, 'words', contains('porelo-planner/planner.sock')),
      ),
    );
    expect(commands, isEmpty);
  });

  // Harm: a socket somebody put at the forward's path is reached while this window holds no master to make it.
  test(
    "a card whose master this window does not hold is unreachable, and a socket at its path is never reached",
    () async {
      cardMaster = (_) => null;
      final path = serviceForwardSocket(card, farServiceSocket(1006, _service));
      final impostor = await ServerSocket.bind(InternetAddress(path, type: InternetAddressType.unix), 0);
      addTearDown(impostor.close);
      var reached = 0;
      impostor.listen((each) {
        reached++;
        each.destroy();
      });

      await expectLater(
        forwardService(card, _service, uid: 1006, dropped: dropped.future),
        throwsA(isA<BlockConnectRefused>().having((each) => each.failure, 'failure', BlockConnectFailure.unreachable)),
      );
      expect([...commands, ...asked], isEmpty);
      await pumpEventQueue();
      expect(reached, 0);
    },
  );

  // Harm: a block's socket handed to a socket somebody else put at the forward's path before the master made its own.
  test('a socket at the forward path not made by the master is not proven, and the forward is cancelled', () async {
    startLoginForward = (command) {
      commands.add(command);
      final operation = command[command.indexOf('-O') + 1];
      // Somebody else binds the path in the master's place.
      if (operation == 'forward') {
        final path = command[command.indexOf('-L') + 1].split(':').first;
        unawaited(
          ServerSocket.bind(InternetAddress(path, type: InternetAddressType.unix), 0).then((impostor) {
            addTearDown(impostor.close);
          }),
        );
      }
      return Process.start('true', const []);
    };

    await expectLater(
      forwardService(card, _service, uid: 1006, dropped: dropped.future),
      throwsA(isA<BlockConnectRefused>().having((each) => each.failure, 'failure', BlockConnectFailure.notProven)),
    );
    final cancel = commands.last;
    expect(cancel.sublist(cancel.indexOf('-O'), cancel.indexOf('-O') + 2), ['-O', 'cancel']);
  }, timeout: const Timeout(Duration(seconds: 60)));

  // Harm: a connection's sockets reach a socket put at the forward's name after the master made its own.
  test('a socket put at the forward path later is not reached', () async {
    final connection = await forwardService(card, _service, uid: 1006, dropped: dropped.future);
    final path = commands.single[commands.single.indexOf('-L') + 1].split(':').first;
    File(path).deleteSync();
    final impostor = await ServerSocket.bind(InternetAddress(path, type: InternetAddressType.unix), 0);
    addTearDown(impostor.close);
    impostor.listen((each) {
      each.write('impostor\n');
      unawaited(each.flush().then((_) => each.destroy()));
    });

    expect(await readOne(connection), matches(RegExp(r'^hello \d+\n$')));
  });

  // Harm: a far path ssh splits, so the master forwards to another socket than the one named.
  test('a service socket with a colon or a blank is wrong use, and nothing is asked', () async {
    for (final socket in ['porelo:planner.sock', 'porelo planner.sock']) {
      await expectLater(
        forwardService(card, BlockService(socket: socket), uid: 1006, dropped: dropped.future),
        throwsA(isA<BlockConnectRefused>().having((each) => each.failure, 'failure', BlockConnectFailure.wrongUse)),
      );
    }
    expect([...commands, ...asked], isEmpty);
  });

  // Harm: a service that is there but takes no connection is read as one that answers, and the block waits on a
  // socket that closes with nothing.
  test('a service that refuses a connection on the machine is refused, and nothing is forwarded', () async {
    farAnswer = 3;

    await expectLater(
      forwardService(card, _service, uid: 1006, dropped: dropped.future),
      throwsA(
        isA<BlockConnectRefused>()
            .having((each) => each.failure, 'failure', BlockConnectFailure.refused)
            .having((each) => each.words, 'words', contains('porelo-planner/planner.sock')),
      ),
    );
    expect(commands, isEmpty);
  });

  // Harm: the check the machine runs reads a socket name with a quote as more than its path, or tells a missing, a
  // refusing and an answering service alike.
  test(
    "the machine's check, run by sh here, tells missing, refusing and answering apart, the path as one word",
    () async {
      await forwardService(card, const BlockService(socket: "it's/a.sock"), uid: 1006, dropped: dropped.future);
      final line = asked.single.last;
      expect(line, endsWith(r" sh '/run/user/1006/it'\''s/a.sock'"));
      final folder = Directory("${where.path}/it's")..createSync();
      final here = line.replaceFirst('/run/user/1006/', '${where.path}/');
      Future<int> checked() async => (await Process.run('sh', ['-c', here])).exitCode;

      expect(await checked(), 1, reason: 'no socket there');
      // A socket nobody listens on: python binds it and closes it, leaving the file.
      final stale = await Process.run('python3', [
        '-I',
        '-c',
        'import socket,sys;s=socket.socket(socket.AF_UNIX);s.bind(sys.argv[1]);s.close()',
        '${folder.path}/a.sock',
      ]);
      expect(stale.exitCode, 0);
      expect(await checked(), 3, reason: 'a socket that refuses');
      File('${folder.path}/a.sock').deleteSync();
      final listening = await ServerSocket.bind(
        InternetAddress('${folder.path}/a.sock', type: InternetAddressType.unix),
        0,
      );
      addTearDown(listening.close);
      listening.listen((each) => each.destroy());
      expect(await checked(), 0, reason: 'a socket that answers');
    },
  );
}
