import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/one_instance.dart';

import '../support/other_sockets.dart';

/// The Dart program of the Flutter SDK that runs this test.
final _dart =
    '${Platform.resolvedExecutable.replaceAll(r'\', '/').split('/bin/cache/').first}/bin/cache/dart-sdk/bin/dart';

/// A launch in a process of its own, as `loopback_launch.dart` describes it.
class _Launch {
  _Launch._(this._process)
    : _said = StreamIterator(_process.stdout.transform(utf8.decoder).transform(const LineSplitter()));

  static Future<_Launch> of(String portFile) async {
    final launch = _Launch._(
      await Process.start(_dart, <String>[
        '--packages=.dart_tool/package_config.json',
        'test/support/loopback_launch.dart',
        portFile,
      ]),
    );
    addTearDown(launch.kill);
    launch._process.stderr.listen(stderr.add);
    expect(await launch._next(), 'ready');
    return launch;
  }

  final Process _process;
  final StreamIterator<String> _said;

  Future<String> _next() async => await _said.moveNext() ? _said.current : 'ended';

  /// Tells it [what], and answers what it says of it.
  Future<String> tell(String what) {
    _process.stdin.writeln(what);
    return _next();
  }

  /// Ends it as a crash does: nothing of its own runs any more.
  Future<void> kill() async {
    _process.kill(ProcessSignal.sigkill);
    await _process.exitCode;
  }
}

/// Two interfaces running is not untidy, it is wrong: each watches every configured machine, so a
/// clearance question is raised twice and answered by whichever window somebody happened to see.
/// The tests at a unix socket are Linux's; the loopback way below is Windows' and macOS', and runs on each.
void main() {
  late Directory runtime;
  late String path;

  setUp(() {
    // This account's alone, as the runtime directory is: the one place its socket is ever removed.
    runtime = Directory.systemTemp.createTempSync('one-');
    if (!Platform.isWindows) Process.runSync('chmod', <String>['700', runtime.path]);
    path = '${runtime.path}/porelo-frontend.sock';
    addTearDown(() => runtime.deleteSync(recursive: true));
  });

  test('the first launch takes charge', () async {
    final first = await OneInstance.take(comeForward: () {}, at: path);

    expect(first.inCharge, isTrue);
    await first.release();
  }, tags: 'linux');

  test('a second launch joins rather than competing, and asks for the window', () async {
    var asked = 0;
    final first = await OneInstance.take(comeForward: () => asked++, at: path);

    final second = await OneInstance.take(comeForward: () {}, at: path);

    expect(second.inCharge, isFalse, reason: 'two would raise everything twice');
    while (asked == 0) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(asked, 1);
    await first.release();
  }, tags: 'linux');

  test('a socket left by a run that died is taken over, not surrendered to', () async {
    // Otherwise one crash means the interface can never be opened again without somebody knowing
    // to delete a file they have never heard of.
    leftBehindAt(path);

    final taking = await OneInstance.take(comeForward: () {}, at: path);

    expect(taking.inCharge, isTrue, reason: taking.unsure);
    await taking.release();
  }, tags: 'linux');

  // Harm: a file of somebody's at the path is deleted, since a connect to a file is refused as to a dead socket.
  test('a file at the path is left alone, and the launch says why it stops', () async {
    File(path).writeAsStringSync('somebody else\'s');

    final taking = await OneInstance.take(comeForward: () {}, at: path);

    expect(taking.inCharge, isFalse);
    expect(taking.unsure, contains('no leftover'));
    expect(File(path).readAsStringSync(), 'somebody else\'s');
  }, tags: 'linux');

  // Harm: under too many open files the probe fails, and a running window's socket is deleted at start.
  test('a probe that fails for a reason of its own leaves the socket, and the launch says so', () async {
    await anotherProgramAt(path);

    final taking = await OneInstance.take(
      comeForward: () {},
      at: path,
      connect: (_) async => throw const SocketException('', osError: OSError('Too many open files', 24)),
    );

    expect(taking.inCharge, isFalse);
    expect(taking.unsure, contains('could not be told'));
    expect(await answersAt(path), isTrue, reason: 'the running window\'s socket was removed');
  }, tags: 'linux');

  // Harm: closing the listener removes whatever is at its path by then, another program's socket included.
  test('a socket put at the path while it runs survives the release', () async {
    final first = await OneInstance.take(comeForward: () {}, at: path);
    expect(first.inCharge, isTrue, reason: first.unsure);

    await anotherProgramAt(path);
    await first.release();

    expect(await answersAt(path), isTrue, reason: 'another program\'s socket was removed');
  }, tags: 'linux');

  // Harm: closing the listener removes whatever is at the name it was bound at by then, another program's socket too.
  test('a socket put at the name it was bound at survives the release', () async {
    String? bound;
    final first = await OneInstance.take(
      comeForward: () {},
      at: path,
      afterLink: (private) async {
        bound = private;
        await anotherProgramAt(private);
      },
    );
    expect(first.inCharge, isTrue, reason: first.unsure);

    await first.release();

    expect(await answersAt(bound!), isTrue, reason: 'another program\'s socket was removed');
  }, tags: 'linux');

  // Harm: a socket put at the name it was bound at before it was held is taken for its own, given the shared name,
  // and its name removed.
  test('a socket put at the name it was bound at before it was held is neither taken nor removed', () async {
    String? bound;
    final taking = await OneInstance.take(
      comeForward: () {},
      at: path,
      afterBind: (private) async {
        bound = private;
        await anotherProgramAt(private);
      },
    );

    expect(taking.inCharge, isFalse);
    expect(FileSystemEntity.typeSync(path, followLinks: false), FileSystemEntityType.notFound);
    expect(await answersAt(bound!), isTrue, reason: 'another program\'s socket was removed');
    await taking.release();
  }, tags: 'linux');

  // Harm: a runtime folder whose path leaves room for the shared name, but not for a longer one beside it, keeps the
  // window from starting at all.
  test('a runtime folder with a long path, where the shared name still fits, is taken charge of', () async {
    // The shared name ends 107 bytes in, the most a unix socket's path may hold.
    final deep = '${runtime.path}/${'d' * (107 - runtime.path.length - '/porelo-frontend.sock'.length - 1)}';
    Directory(deep).createSync();
    Process.runSync('chmod', <String>['700', deep]);

    final taking = await OneInstance.take(comeForward: () {}, at: '$deep/porelo-frontend.sock');

    expect(taking.inCharge, isTrue, reason: taking.unsure);
    await taking.release();
  }, tags: 'linux');

  // Harm: two launches at once both find the path free and both take charge.
  test('of two launches at once, one takes charge', () async {
    final both = await Future.wait([
      OneInstance.take(comeForward: () {}, at: path),
      OneInstance.take(comeForward: () {}, at: path),
    ]);

    expect(both.where((each) => each.inCharge), hasLength(1));
    for (final each in both) {
      await each.release();
    }
  }, tags: 'linux');

  // Harm: a socket made where others may put files, whose leftover can later never be told from theirs.
  test('a folder others may write is not used, and the launch says why it stops', () async {
    Process.runSync('chmod', <String>['770', runtime.path]);

    final taking = await OneInstance.take(comeForward: () {}, at: path);

    expect(taking.inCharge, isFalse);
    expect(taking.unsure, contains('not yours alone'));
    expect(runtime.listSync(), isEmpty);
  }, tags: 'linux');

  test('releasing leaves nothing behind for the next launch to trip over', () async {
    final first = await OneInstance.take(comeForward: () {}, at: path);

    await first.release();

    expect(runtime.listSync(), isEmpty, reason: 'neither the path nor the name it was bound at stays');
  }, tags: 'linux');

  group('over the loopback address, as on Windows', () {
    late String portFile;

    setUp(() {
      portFile = '${Directory.systemTemp.path}/porelo-one-${DateTime.now().microsecondsSinceEpoch}.port';
      addTearDown(() {
        for (final file in <File>[File(portFile), File('$portFile.lock')]) {
          if (file.existsSync()) file.deleteSync();
        }
      });
    });

    // Harm: an impatient second double click opens two windows, and each question is raised twice.
    test('of two processes started at once exactly one takes charge, and the other brings it forward', () async {
      final both = await Future.wait(<Future<_Launch>>[_Launch.of(portFile), _Launch.of(portFile)]);
      for (var round = 1; round <= 20; round++) {
        final said = await Future.wait(<Future<String>>[for (final each in both) each.tell('take')]);
        expect(said, unorderedEquals(<String>['in charge', 'joined']), reason: 'round $round');
        final first = both[said.indexOf('in charge')];
        expect(await first.tell('asked'), 'asked');
        expect(await first.tell('leave'), 'left');
        expect(File(portFile).existsSync(), isFalse, reason: 'round $round');
      }
    });

    // Harm: one crash, and the interface never opens again.
    test('after a run that was killed, the next start takes charge', () async {
      final first = await _Launch.of(portFile);
      expect(await first.tell('take'), 'in charge');
      final next = await _Launch.of(portFile);
      expect(await next.tell('take'), 'joined');
      await first.kill();
      expect(File(portFile).existsSync(), isTrue, reason: 'a killed run removes nothing');

      expect(await next.tell('take'), 'in charge');
    });

    // Harm: a start waits without end for a window that never answers, or opens beside it.
    test('where another run holds the lock and does not answer, the launch says why it stops', () async {
      final other = await _Launch.of(portFile);
      expect(await other.tell('take'), 'in charge');
      File(portFile).deleteSync();

      final taking = await OneInstance.take(
        comeForward: () {},
        at: portFile,
        overLoopback: true,
        patience: const Duration(milliseconds: 200),
      );

      expect(taking.inCharge, isFalse);
      expect(taking.unsure, contains('$portFile.lock could not be locked'));
      expect(File(portFile).existsSync(), isFalse);
    });

    // Harm: the window that stays is no longer found, and the next start opens a second one beside it.
    test('leaving never removes the port file of another run', () async {
      final first = await OneInstance.take(comeForward: () {}, at: portFile, overLoopback: true);
      File(portFile).writeAsStringSync('1');

      await first.release();

      expect(File(portFile).readAsStringSync(), '1');
    });

    test('a second launch joins rather than competing, and asks for the window', () async {
      var asked = 0;
      final first = await OneInstance.take(comeForward: () => asked++, at: portFile, overLoopback: true);

      final second = await OneInstance.take(comeForward: () {}, at: portFile, overLoopback: true);

      expect(first.inCharge, isTrue);
      expect(second.inCharge, isFalse, reason: 'two would raise everything twice');
      while (asked == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      await first.release();
      expect(File(portFile).existsSync(), isFalse, reason: 'the next launch must not trip over it');
    });

    test('a port some other program answers on after a crash is taken over, not surrendered to', () async {
      final other = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(other.close);
      other.listen((from) {
        from.write('SSH-2.0-somebody-else\n');
        from.destroy();
      });
      File(portFile).writeAsStringSync('${other.port}');

      final taking = await OneInstance.take(comeForward: () {}, at: portFile, overLoopback: true);

      expect(taking.inCharge, isTrue);
      await taking.release();
    });

    test('a port file that names nothing is taken over', () async {
      File(portFile).writeAsStringSync('not a port');

      final taking = await OneInstance.take(comeForward: () {}, at: portFile, overLoopback: true);

      expect(taking.inCharge, isTrue);
      await taking.release();
    });
  });

  // Harm: on a Mac, whose system lacks the calls a unix socket is proven with, no window starts at all; or another
  // account of the same Mac reads the port, also only while the file is made.
  test('on macOS the window is held over the loopback address, its port file its owner\'s from the start', () async {
    final folder = Directory.systemTemp.createTempSync('porelo-one-mac-');
    final linux = desk;
    final ran = <String>[];
    desk = Desk.of(
      'macos',
      {'HOME': folder.path},
      run: (executable, arguments) {
        ran.add(executable);
        return Process.run(executable, arguments);
      },
    );
    addTearDown(() {
      desk = linux;
      folder.deleteSync(recursive: true);
    });

    final first = await OneInstance.take(comeForward: () {});
    addTearDown(first.release);
    final second = await OneInstance.take(comeForward: () {});

    expect(first.inCharge, isTrue, reason: first.unsure);
    expect(second.inCharge, isFalse, reason: 'two would raise everything twice');
    final file = File('${folder.path}/.local/state/porelo/frontend.port');
    expect(int.tryParse(file.readAsStringSync()), isNotNull);
    expect(file.statSync().mode & 0x1ff, 0x180);
    expect(ran, ['mktemp'], reason: 'its rights are those it was made with, not set afterwards');
    expect(
      [for (final each in file.parent.listSync()) each.path],
      unorderedEquals([file.path, '${file.path}.lock']),
      reason: 'nothing it was made with stays',
    );
  }, testOn: '!windows');
}
