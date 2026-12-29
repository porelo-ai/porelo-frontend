import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/task_view.dart';
import 'package:porelo_frontend/src/app/viewer_systems.dart';
import 'package:porelo_frontend/src/app/windows_viewer.dart';
import 'package:porelo_frontend/src/wire/backend.dart';

/// A viewer that connects when told to, and ends when told to or stopped.
class _Viewer implements RunningViewer {
  final over = Completer<void>();
  String words = '';
  bool stopped = false;

  @override
  int get pid => 4711;

  @override
  Future<void> get ended => over.future;

  @override
  Future<String> get lastWords async => words;

  void end() => over.isCompleted ? null : over.complete();

  @override
  Future<void> stop() async {
    stopped = true;
    end();
  }
}

/// This system with a stand-in for the viewer: the socket, its folder and the command are real.
class _System extends ViewerSystem {
  _System(this.parent, {this.started}) : super.base();

  final String parent;

  /// Completes the start of the viewer, where a test holds it.
  final Future<void>? started;
  final viewer = _Viewer();
  final opened = Completer<String>();
  final commands = <Process>[];
  List<String> arguments = const [];
  bool released = false;
  ViewDoor? door;

  @override
  String? find() => '/viewer';

  @override
  ViewerInstall get install => (command: 'install it', without: '');

  @override
  Future<ViewDoor> open() async => door ??= await SocketDoor.under(parent);

  @override
  Future<RunningViewer> startViewer(String path, List<String> arguments) async {
    this.arguments = arguments;
    if (!opened.isCompleted) opened.complete(arguments.last);
    await started;
    return viewer;
  }

  @override
  Future<Process> startCommand(List<String> line) async {
    final process = await super.startCommand(line);
    commands.add(process);
    return process;
  }

  @override
  void release() => released = true;
}

class _OtherPeer implements ViewDoor {
  _OtherPeer(this._real, this._of);

  final PortDoor _real;
  final int? Function(int from, int to) _of;

  @override
  String get address => _real.address;

  @override
  Stream<Socket> get arrivals => _real.arrivals;

  @override
  bool isOf(Socket socket, int? pid) => _of(socket.remotePort, socket.port) == pid;

  @override
  Future<void> close() => _real.close();
}

Future<Socket> _connect(String path) => Socket.connect(InternetAddress(path, type: InternetAddressType.unix), 0);

Future<bool> _gone(int pid) async {
  for (var tries = 0; tries < 50; tries++) {
    if (!Process.runSync('/bin/kill', ['-0', '$pid']).exitCode.isEven) return true;
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
  return false;
}

void main() {
  late Directory parent;
  setUp(() {
    parent = Directory.systemTemp.createTempSync('view');
    Process.runSync('chmod', ['700', parent.path]);
    parent = Directory(parent.resolveSymbolicLinksSync());
  });
  tearDown(() => parent.deleteSync(recursive: true));
  List<String>? echo(String marker) => ['/bin/sh', '-c', 'printf RFB; exec cat'];

  group('on Linux and macOS', () {
    // Harm: another program of this account sees or drives the task's screen.
    test("a second connection to the view's socket is never carried", () async {
      final system = _System(parent.path);
      final done = TaskView(system, echo).run();
      final path = await system.opened.future;
      // Closed without a byte, or refused before it was a connection at all.
      Future<(Socket?, String)> what() async {
        try {
          final socket = await _connect(path);
          final first = await socket.cast<List<int>>().firstWhere((_) => true, orElse: () => const []);
          return (socket, utf8.decode(first));
        } on Object {
          return (null, '');
        }
      }

      final both = await Future.wait([what(), what()]);
      expect([for (final (_, said) in both) said], unorderedEquals(['RFB', '']));
      await expectLater(_connect(path), throwsA(isA<SocketException>()), reason: 'nothing listens any more');
      for (final (socket, _) in both) {
        socket?.destroy();
      }
      expect(await done, isNull);
    }, testOn: '!windows');

    // Harm: another account reaches the screen.
    test('the socket and its folder are for this account alone, and a shared folder is refused', () async {
      final door = await SocketDoor.under(parent.path);
      expect(FileStat.statSync(door.address).mode & 0x1ff, 0x180);
      expect(FileStat.statSync(File(door.address).parent.path).mode & 0x1ff, 0x1c0);
      await door.close();
      expect(parent.listSync(), isEmpty);
      Process.runSync('chmod', ['777', parent.path]);
      await expectLater(SocketDoor.under(parent.path), throwsA(isA<FileSystemException>()));
      Process.runSync('chmod', ['700', parent.path]);
    }, testOn: '!windows');

    // Harm: a process or a way to the screen stays behind.
    for (final who in ['the viewer', 'the command', 'the window', 'the connection']) {
      test('$who ending ends the others and leaves nothing', () async {
        final system = _System(parent.path);
        final view = TaskView(system, echo);
        final done = view.run();
        final viewer = await _connect(await system.opened.future);
        final closed = Completer<void>();
        final seen = Completer<void>();
        viewer.listen(
          (_) => seen.isCompleted ? null : seen.complete(),
          onDone: closed.complete,
          onError: (Object _) => closed.complete(),
        );
        await seen.future;
        expect(parent.listSync(), isEmpty, reason: 'a killed window would leave the folder');
        switch (who) {
          case 'the viewer':
            system.viewer.end();
          case 'the command':
            system.commands.single.kill();
          case 'the window':
            await view.end();
          case 'the connection':
            viewer.destroy();
        }
        expect(await done, isNull, reason: 'the screen was seen');
        if (who != 'the connection') await closed.future;
        expect(system.viewer.stopped, isTrue);
        expect(system.released, isTrue);
        expect(await _gone(system.commands.single.pid), isTrue);
        expect(parent.listSync(), isEmpty);
      }, testOn: '!windows');
    }

    // Harm: a command that does not listen outlives the window.
    test('a command that ignores the request to end is ended by force, and the end waits for it', () async {
      final system = _System(parent.path);
      final view = TaskView(system, (_) => ['/bin/sh', '-c', "trap '' TERM; printf RFB; while :; do sleep 0.1; done"]);
      final done = view.run();
      final viewer = await _connect(await system.opened.future);
      await viewer.first;
      await view.end();
      expect(Process.runSync('/bin/kill', ['-0', '${system.commands.single.pid}']).exitCode, isNot(0));
      await done;
    }, testOn: '!windows');

    // Harm: a view that is only starting while the window closes stays behind.
    test('leaving the window waits for a view that is still starting, and opens none after', () async {
      final started = Completer<void>();
      final system = _System(parent.path, started: started.future);
      final views = TaskViews(system: () => system);
      final machine = Machine(name: 'here', socketPath: Backend.local().socketPath);
      final done = views.open(machine, 'work');
      await system.opened.future;
      expect(views.holds(machine, 'work'), isTrue);
      expect(await views.open(machine, 'work'), isNull, reason: 'one view of a task');
      var left = false;
      final leaving = views.letGo().then((_) => left = true);
      await pumpEventQueue();
      expect(left, isFalse, reason: 'its viewer is not started yet, so it could not be ended');
      started.complete();
      await leaving;
      await done;
      expect(system.viewer.stopped, isTrue);
      expect(system.commands, isEmpty);
      expect(parent.listSync(), isEmpty);
      expect(await views.open(machine, 'other'), isNull);
      expect(views.holds(machine, 'other'), isFalse);
    }, testOn: '!windows');

    // Harm: a login's words reach the viewer as picture bytes, or are shown as the command's.
    test('what a login prints reaches neither the viewer nor the words of a failed command', () async {
      Future<(List<int>, ViewNotOpened?)> carried(String rest) async {
        final system = _System(parent.path);
        final done = TaskView(
          system,
          (marker) => ['/bin/sh', '-c', 'echo Welcome; echo Welcome >&2; echo $marker; echo $marker >&2; $rest'],
        ).run();
        final viewer = await _connect(await system.opened.future);
        final said = <int>[];
        await viewer.forEach(said.addAll);
        return (said, await done);
      }

      final (picture, none) = await carried('printf RFB');
      expect(utf8.decode(picture), 'RFB');
      expect(none, isNull);
      final (nothing, failed) = await carried('echo "this task has no view" >&2; exit 3');
      expect(nothing, isEmpty);
      expect(failed!.sentence, 'The command that opens it ended at once and said:');
      expect(failed.said, 'this task has no view');
      // The command never ran: what came is the login's, but where ssh itself failed.
      Future<ViewNotOpened?> before(String login) async {
        final system = _System(parent.path);
        final done = TaskView(system, (marker) => ['/bin/sh', '-c', '$login; : $marker']).run();
        final viewer = await _connect(await system.opened.future);
        await viewer.drain<void>();
        return done;
      }

      final login = await before('echo "Type your password" >&2; exit 1');
      expect(login!.sentence, 'The command that opens it ended at once and said nothing (exit code 1).');
      expect(login.said, isEmpty);
      expect((await before('echo "ssh: no route" >&2; exit 255'))!.said, 'ssh: no route');
      final (_, silent) = await carried('exit 7');
      expect(silent!.sentence, 'The command that opens it ended at once and said nothing (exit code 7).');
    }, testOn: '!windows');

    // Harm: a view opened without what keeps the clipboards apart.
    test('the viewer is started with the options of its system and the way in last', () async {
      final system = _System(parent.path);
      final view = TaskView(system, echo);
      final done = view.run();
      final path = await system.opened.future;
      expect(system.arguments, [...system.options, path]);
      expect(system.arguments, containsAll(['-AcceptClipboard=0', '-SendClipboard=0']));
      await view.end();
      await done;
    }, testOn: '!windows');

    // Harm: a real viewer that ends at once, as without a display, is not said, since reading its words fails.
    test('the last words of a program that ends at once are read, and held within a bound', () async {
      Future<String> of(String script) async {
        final viewer = ViewerProcess(await Process.start('/bin/sh', ['-c', script]));
        await viewer.ended;
        return viewer.lastWords;
      }

      expect(await of('echo one; echo "no display" >&2; exit 1'), allOf(contains('one'), contains('no display')));
      expect((await of('head -c 100000 /dev/zero; echo end')), hasLength(8192));
      // One that left its outputs to another program is not waited for.
      expect(await of('echo gone >&2; sleep 3 &'), contains('gone'));
    }, testOn: '!windows');

    // Harm: a viewer that does not start leaves the person before nothing, and a door open.
    test('a viewer that ends before it is connected is said with its words', () async {
      final system = _System(parent.path);
      final done = TaskView(system, echo).run();
      await system.opened.future;
      system.viewer
        ..words = "Can't open display"
        ..end();
      final failed = await done;
      expect(failed!.sentence, 'The viewer ended before it was connected and said:');
      expect(failed.said, "Can't open display");
      expect(system.commands, isEmpty);
      expect(parent.listSync(), isEmpty);
    }, testOn: '!windows');
  });

  // Harm: a program's words forge or hide text, or push the dialog's button off the window.
  test('what is shown of an error output is plain and bounded', () {
    expect(ViewNotOpened.shownOf('\x1b[31mred\x1b[0m\r\n\x07b\u202el\n\n'), 'red\nbl');
    expect(ViewNotOpened.shownOf([for (var i = 0; i < 20; i++) 'line $i'].join('\n')).split('\n'), [
      for (var i = 12; i < 20; i++) 'line $i',
    ]);
    expect(ViewNotOpened.shownOf('x' * 9000).length, ViewNotOpened.mostCharacters);
  });

  // Harm: a view of another task of the same name, or a name that runs as a command.
  test('the command goes to the task its row names, or nowhere', () {
    const task = r'''a b'; touch /tmp/x; '$(id)''';
    final here = Machine(name: 'here', socketPath: Backend.local().socketPath);
    expect(viewCommand(here, task, 'M'), ['porelo', 'task', 'view', task, '--stdio']);
    expect(viewCommand(const Machine(name: 'far', socketPath: '/tmp/forwarded.sock'), task, 'M'), isNull);
    expect(viewCommand(const Machine(name: 'far', host: '-oProxyCommand=x', socketPath: ''), task, 'M'), isNull);
    final far = viewCommand(
      const Machine(name: 'far', host: 'me@far', remoteSocket: '/run/user/1/s', socketPath: '/tmp/t.sock'),
      task,
      'M',
    )!;
    expect(far, containsAllInOrder(['-T', '-o', 'BatchMode=yes', '-o', 'ControlMaster=no', '-o', 'ControlPath=none']));
    expect(far[far.length - 2], 'me@far');
    // What the far shells make of the line, with a stand-in for the command.
    if (Platform.isWindows) return;
    final bin = Directory('${parent.path}/bin')..createSync();
    File('${bin.path}/porelo').writeAsStringSync('#!/bin/sh\nprintf "%s|" "\$@"\n');
    Process.runSync('chmod', ['700', '${bin.path}/porelo']);
    final ran = Process.runSync(
      '/bin/sh',
      ['-c', far.last],
      environment: {'HOME': parent.path, 'SHELL': '/bin/sh', 'PATH': '${bin.path}:/usr/bin:/bin'},
      includeParentEnvironment: false,
    );
    expect(ran.stdout, 'M\ntask|view|$task|--stdio|');
    expect(ran.stderr, 'M\n');
  });

  group('on Windows', () {
    Uint8List table(List<(int from, int to, int pid)> rows) {
      final data = ByteData(4 + rows.length * 24)..setUint32(0, rows.length, Endian.little);
      for (final (at, (from, to, pid)) in rows.indexed) {
        final row = 4 + at * 24;
        data
          ..setUint32(row, 5, Endian.little)
          ..setUint32(row + 4, 0x7f000001)
          ..setUint16(row + 8, from)
          ..setUint32(row + 12, 0x7f000001)
          ..setUint16(row + 16, to)
          ..setUint32(row + 20, pid, Endian.little);
      }
      return data.buffer.asUint8List();
    }

    // Harm: another program of any account on the computer sees or drives the task's screen over the port.
    test(
      'a connection of another process than the viewer, or one that cannot be told, is closed without a byte',
      () async {
        final system = _System(parent.path);
        int? owner;
        final port = PortDoor(await ServerSocket.bind(InternetAddress.loopbackIPv4, 0), () => null);
        system.door = _OtherPeer(port, (from, to) => owner);
        final done = TaskView(system, echo).run();
        final to = int.parse((await system.opened.future).split('::').last);
        await pumpEventQueue();
        for (final other in [null, 99]) {
          owner = other;
          final stranger = await Socket.connect(InternetAddress.loopbackIPv4, to);
          expect(await stranger.fold<int>(0, (all, bytes) => all + bytes.length), 0);
        }
        owner = 4711;
        final viewer = await Socket.connect(InternetAddress.loopbackIPv4, to);
        expect(utf8.decode(await viewer.first), 'RFB');
        await expectLater(Socket.connect(InternetAddress.loopbackIPv4, to), throwsA(isA<SocketException>()));
        viewer.destroy();
        await done;
      },
      skip: Platform.isWindows ? 'its command is a shell of Linux' : null,
    );

    test("the other end's process is read from Windows' table, never the window's own end", () {
      final rows = table([(5000, 6000, 1), (6000, 5000, 2), (5000, 7000, 3)]);
      expect(ownerOf(rows, from: 5000, to: 6000), 1);
      expect(ownerOf(rows, from: 5001, to: 6000), isNull);
      expect(ownerOf(null, from: 5000, to: 6000), isNull);
      expect(ownerOf(Uint8List(3), from: 5000, to: 6000), isNull);
    });
  });

  // Harm: a viewer that takes the task's clipboard, or stays with a question when the window was killed.
  test('each system starts the viewer with the clipboard apart and an end of its own', () {
    for (final system in [LinuxViewer(environment: const {}), MacViewer(), WindowsViewer(environment: const {})]) {
      expect(
        system.options,
        containsAll(['-AcceptClipboard=0', '-SendClipboard=0', '-ReconnectOnError=0', '-AlertOnFatalError=0']),
      );
      expect(system.options.contains('-SendPrimary=0'), system is LinuxViewer, reason: 'only Linux knows it');
    }
  });

  // Harm: a command that installs nothing, or a program somebody put in the folder the window was started in.
  test('the viewer is found by its absolute path alone, and a missing one names the command of the system', () {
    final bin = Directory('${parent.path}/bin')..createSync();
    LinuxViewer on(String path, [String release = '']) =>
        LinuxViewer(environment: {'PATH': path}, osRelease: () => release);
    expect(on(bin.path).find(), isNull);
    if (!Platform.isWindows) {
      File('${bin.path}/vncviewer').writeAsStringSync('');
      expect(on(bin.path).find(), isNull, reason: 'it cannot be run');
      Process.runSync('chmod', ['700', '${bin.path}/vncviewer']);
      expect(on('.:${bin.path}').find(), '${bin.path}/vncviewer');
    }
    expect(on('', 'ID=ubuntu\nID_LIKE=debian\n').install.command, 'sudo apt install tigervnc-viewer');
    expect(on('', 'NAME=x\nID=fedora\n').install.command, 'sudo dnf install tigervnc');
    expect(on('', 'ID="rocky"\nID_LIKE="rhel centos fedora"\n').install.command, 'sudo dnf install tigervnc');
    expect(MacViewer(viewer: '${parent.path}/none').find(), isNull);
    expect(MacViewer().install.command, 'brew install --cask tigervnc');
    expect(WindowsViewer(environment: const {}).find(), isNull);
    expect(WindowsViewer(environment: const {}).install.command, 'winget install --id TigerVNC.TigerVNC -e');
  });
}
