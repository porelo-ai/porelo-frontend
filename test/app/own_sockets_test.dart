// dart:io opens no unix socket on Windows. Run on macOS too, whose proof of a socket's maker is another than Linux'.
@TestOn('!windows')
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/forward_records.dart';
import 'package:porelo_frontend/src/app/mac_sockets.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/own_sockets.dart';
import 'package:porelo_frontend/src/app/tunnel.dart';
import 'package:porelo_host/porelo_host.dart' show unixSocketPathLimitOnMac;

import '../support/other_sockets.dart';

/// Whose a socket is, against real sockets of other processes.
void main() {
  late Directory where;

  void mode(String bits, String path) => expect(Process.runSync('chmod', [bits, path]).exitCode, 0);

  setUp(() {
    // Resolved, since macOS' folder for temporary files is reached through a link, which is refused.
    where = Directory(Directory.systemTemp.createTempSync('os-').resolveSymbolicLinksSync());
    mode('700', where.path);
    addTearDown(() => where.deleteSync(recursive: true));
  });

  // Harm: every machine ends as not ready, since the socket of the window's own ssh is never taken.
  test('the socket a process listens on is taken as made by it, and removed as such', () async {
    final socket = '${where.path}/s';
    final ssh = await listeningAt(socket);

    final made = madeBy(ssh.pid, socket);

    expect(made, isNotNull);
    expect(await answersAt(made!.through!), isTrue);
    expect(removeSocketIfStill(socket, made), isTrue);
    expect(FileSystemEntity.typeSync(socket, followLinks: false), FileSystemEntityType.notFound);
  });

  // Harm: the window speaks to another program as if it were the machine's daemon, and later removes its socket.
  test("another process's socket is not taken as the launch's own, and is left alone", () async {
    final socket = '${where.path}/s', other = '${where.path}/other';
    final ssh = await listeningAt(socket);
    await anotherProgramAt(other);

    expect(madeBy(ssh.pid, other), isNull);
    expect(await removeLeftover(other), isFalse);
    expect(await answersAt(other), isTrue);
  });

  // Harm: a socket put at the name after ssh made its own is spoken to, or removed, as ssh's.
  test('a socket that took the name later is neither reached nor removed', () async {
    final socket = '${where.path}/s';
    final ssh = await listeningAt(socket);
    final made = madeBy(ssh.pid, socket)!;
    addTearDown(made.release);

    await anotherProgramAt(socket);

    // Linux still reaches the very file it holds; macOS has only the name, and gives it up.
    if (Platform.isMacOS) expect(made.through, isNull);
    expect(removeSocketIfStill(socket, made), isFalse);
    expect(await answersAt(socket), isTrue);
  });

  // Harm: a machine never connects again after a crash, since the socket left behind stands in the way for good.
  test('a socket nobody holds any more is removed', () async {
    final socket = '${where.path}/s';
    leftBehindAt(socket);

    expect(await removeLeftover(socket), isTrue);
    expect(FileSystemEntity.typeSync(socket, followLinks: false), FileSystemEntityType.notFound);
  });

  // Harm: another account puts its own file or socket where the window looks for its own, or loses one to it.
  test(
    'nothing in a folder others may write to is an own place, a leftover or, on macOS, made by the launch',
    () async {
      final socket = '${where.path}/s', left = '${where.path}/left';
      final ssh = await listeningAt(socket);
      leftBehindAt(left);
      mode('777', where.path);

      expect(inOwnDirectory(socket), isFalse);
      expect(whyNotInOwnDirectory(socket), contains('not yours alone'));
      expect(await removeLeftover(left), isFalse);
      expect(FileSystemEntity.typeSync(left, followLinks: false), FileSystemEntityType.unixDomainSock);
      if (Platform.isMacOS) expect(madeBy(ssh.pid, socket), isNull);
    },
  );

  // Harm: another account swaps the person's folder for its own from the folder above, and the window speaks to it.
  test('a folder below one others may write to is refused, and that one is named', () async {
    final open = Directory('${where.path}/open')..createSync();
    final inside = Directory('${open.path}/inside')..createSync();
    mode('700', inside.path);
    final ssh = await listeningAt('${inside.path}/s');
    mode('777', open.path);

    expect(madeBy(ssh.pid, '${inside.path}/s'), isNull);
    expect(whyNotInOwnDirectory('${inside.path}/s'), contains(': ${open.path} is'));
  }, testOn: 'mac-os');

  // Harm: a folder reached through a link is judged, while what the link names next is spoken to.
  test('a folder reached through a link is no own place', () {
    Directory('${where.path}/real').createSync();
    mode('700', '${where.path}/real');
    Link('${where.path}/link').createSync('${where.path}/real');

    expect(inOwnDirectory('${where.path}/real/s'), isTrue);
    expect(inOwnDirectory('${where.path}/link/s'), isFalse);
  });

  // Harm: a connection is reported up without the socket being ssh's, or a socket stays behind once it is let go.
  test('a machine is up over the socket its own process made, and letting go leaves no socket', () async {
    final socket = '${where.path}/s';
    final tunnel = Tunnel(
      Machine(
        name: 'build',
        socketPath: socket,
        host: 'user@build',
        remoteSocket: '/run/user/1001/porelo/porelod.sock',
      ),
      start: (_) => Process.start('python3', [
        '-c',
        'import os,socket,sys,time\nos.umask(0o177)\ns=socket.socket(socket.AF_UNIX)\n'
            's.bind(sys.argv[1])\ns.listen(4)\ntime.sleep(300)\n',
        socket,
      ]),
    );
    addTearDown(tunnel.drop);

    await tunnel.raise();
    expect(tunnel.state, TunnelState.up, reason: tunnel.problem);
    await tunnel.drop();

    expect(FileSystemEntity.typeSync(socket, followLinks: false), FileSystemEntityType.notFound);
  });

  // Harm: a connection an earlier run left is never told from another program's, and the machine stays shut, or the
  // other program is ended for it.
  test(
    "a process of this account is read with its owner and each argument as it is, and root's with neither",
    () async {
      final table = ProcessTable.of(Platform.operatingSystem);
      final process = await Process.start('/bin/sleep', ['97', '0.5'], environment: {'NOT_ONE': 'x'});
      addTearDown(() async {
        process.kill();
        await process.exitCode;
      });
      expect(table.ownerOf(process.pid), table.myUid);
      expect(table.argumentsOf(process.pid), ['/bin/sleep', '97', '0.5']);
      expect(table.ownerOf(1), isNot(table.myUid));
    },
  );

  test("a Mac's answer on a process gives its arguments alone, or nothing where it is cut off", () {
    List<int> answer(int count, List<String> words) => [
      ...[count, 0, 0, 0],
      ...utf8.encode('/usr/bin/ssh'),
      ...[0, 0, 0, 0],
      for (final each in words) ...[...utf8.encode(each), 0],
    ];
    final whole = answer(3, ['ssh', '', '-o ControlPath="/a b"', 'HOME=/x']);
    expect(macArgumentsIn(Uint8List.fromList(whole)), ['ssh', '', '-o ControlPath="/a b"']);
    expect(macArgumentsIn(Uint8List.fromList(answer(3, ['ssh', '-M']))), isNull);
    expect(macArgumentsIn(Uint8List(0)), isNull);
  });

  group("a Mac's sockets", () {
    final before = desk;
    setUp(() => desk = Desk.of('macos', {'HOME': where.path}));
    tearDown(() => desk = before);

    // Harm: the folder is made as the umask says, and every account of the Mac enters it.
    test('lie in a folder made for the person alone, and no other folder is made', () {
      Machine.makeSocketFolderOnMac(Machine.endpointFor('build'));
      Machine.makeSocketFolderOnMac('${where.path}/elsewhere/s');

      expect(FileStat.statSync('${where.path}/.cache/porelo/ssh').mode & 0x1ff, 0x1c0);
      expect(FileStat.statSync('${where.path}/.cache').mode & 0x1ff, 0x1c0);
      expect(Directory('${where.path}/elsewhere').existsSync(), isFalse);
    });

    // Harm: a folder the person opened on purpose has its rights changed behind their back.
    test('leave a folder that is there as it is', () {
      Directory('${where.path}/.cache').createSync();
      mode('755', '${where.path}/.cache');

      makeOwnFolder('${where.path}/.cache/porelo/ssh');

      expect(FileStat.statSync('${where.path}/.cache').mode & 0x1ff, 0x1ed);
    });

    // Harm: a machine with a long name never connects, or two of them share one socket.
    test('have paths a Mac can bind, whatever the machine is called', () {
      desk = Desk.of('macos', {'HOME': '/Users/somebody'});
      final paths = [
        for (final name in ['build', 'b' * 200, '${'b' * 200}c']) Machine.endpointFor(name),
      ];

      expect(paths.toSet(), hasLength(3));
      expect(paths, everyElement(startsWith('/Users/somebody/.cache/porelo/ssh/')));
      expect(paths.map((each) => each.length), everyElement(lessThanOrEqualTo(unixSocketPathLimitOnMac)));
    });
  });
}
