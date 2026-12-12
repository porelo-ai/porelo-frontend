import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_frontend/src/app/block_host.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/app/ssh_console.dart';

import '../features/support/world.dart';

/// Tunnels that read one login uid, or none, where the window would ask ssh.
class _Tunnels extends FakeTunnels {
  int? uid = 1006;
  final asked = <String>[];

  @override
  Future<int?> loginUidOn(Machine machine) async {
    asked.add(machine.name);
    return uid;
  }
}

/// A frame that records the terminals a block has it open on a machine.
class _Frame implements BlockFrame {
  final here = <String?>[];
  final on = <(String, List<String>, String?, String?, String?)>[];

  @override
  Future<void> terminalHere(String? typedLine, {String? title, String? explanation}) async => here.add(typedLine);

  @override
  Future<void> terminalOn(
    Machine machine,
    List<String> command,
    String? typedLine, {
    String? title,
    String? explanation,
  }) async => on.add((machine.name, command, typedLine, title, explanation));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _Tunnels tunnels;
  late Machines machines;
  late WindowBlockHost host;
  late _Frame frame;
  late List<List<String>> ran;
  const far = Machine(
    name: 'far',
    socketPath: '/nowhere/far.sock',
    host: 'far.example',
    remoteSocket: '/run/user/1006/porelo/porelod.sock',
  );
  const forwarded = Machine(name: 'forwarded', socketPath: '/nowhere/forwarded.sock');

  setUp(() async {
    final settings = Settings(MemorySettingsStore());
    final backend = FakeBackend(const []);
    addTearDown(backend.stop);
    tunnels = _Tunnels();
    machines = Machines(settings, reach: (machine) => backend, tunnels: tunnels);
    await machines.load();
    await machines.add(far);
    await machines.add(forwarded);
    host = WindowBlockHost('b', machines: machines, shell: ShellModel(), settings: settings);
    host.frame = frame = _Frame();
    ran = [];
    host.runProgram = (program, arguments, {inDirectory, environment = const {}, input}) async {
      ran.add([program, ...arguments]);
      return (code: 3, out: 'said', err: 'refused');
    };
    addTearDown(machines.dispose);
    addTearDown(host.dispose);
    await pumpEventQueue();
  });

  // Harm: a command a block runs on another machine reaches a daemon through the wrong runtime directory, or never
  // reaches that machine at all.
  test('a command on an ssh machine is run there over ssh with the far account\'s runtime directory', () async {
    final answer = await host.run('far', const ['id', '-u']);
    expect((answer.exit, answer.out, answer.err), (3, 'said', 'refused'));
    expect(tunnels.asked, ['far']);
    final line = ran.single;
    expect(line.first, endsWith('ssh'));
    expect(line, containsAllInOrder(['far.example']));
    expect(line.last, contains('XDG_RUNTIME_DIR=/run/user/1006'));
    expect(line.last, contains('id -u'));
  });

  // Harm: an argument with a space, a quote or a dollar sign is split, expanded or run as another command on the
  // far side.
  test('each argument reaches the far shell as the same one word', () async {
    const words = ['printf', '[%s]', 'a b', "it's", r'$HOME', r'$(echo marker)', '; echo marker', '', '-x'];
    await host.run('far', words);
    // What ssh hands the far account's login shell, run here by the shell that stands in for it.
    final far = await Process.run('sh', ['-c', ran.single.last], environment: {'SHELL': '/bin/sh'});
    expect(far.stdout, '[a b][it\'s][\$HOME][\$(echo marker)][; echo marker][][-x]');
  });

  // Harm: a command on a machine whose uid could not be read runs with the wrong runtime directory, or the window
  // guesses one.
  test('a login uid that cannot be read refuses, and nothing is run', () async {
    tunnels.uid = null;
    await expectLater(
      host.run('far', const ['echo', 'marker']),
      throwsA(isA<BlockRefusal>().having((each) => each.name, 'name', 'NoLogin')),
    );
    expect(ran, isEmpty);
  });

  // Harm: a command for a machine with no program named runs ssh with nothing, and opens a shell there.
  test('no program on an ssh machine is refused before ssh is run', () async {
    await expectLater(
      host.run('far', const []),
      throwsA(isA<BlockRefusal>().having((each) => each.name, 'name', 'NoProgram')),
    );
    expect(ran, isEmpty);
  });

  // Harm: a command or terminal meant for a machine reached through a socket somebody else forwards runs on this
  // computer, as the person here.
  test('a machine with no command line refuses in words and runs nothing on this computer', () async {
    final refused = throwsA(
      isA<BlockRefusal>()
          .having((each) => each.name, 'name', 'NoCommandLine')
          .having((each) => each.notOffered, 'notOffered', isFalse)
          .having((each) => each.words, 'words', contains('no command line')),
    );
    await expectLater(host.run('forwarded', const ['echo', 'marker']), refused);
    await expectLater(host.terminal('forwarded', typedLine: 'echo marker'), refused);
    expect(ran, isEmpty);
    expect(tunnels.asked, isEmpty);
    expect(frame.here, isEmpty);
    expect(frame.on, isEmpty);
  });

  // Harm: a terminal for an ssh machine opens on this computer, or without the line typed.
  test('a terminal on an ssh machine asks the frame with that machine\'s ssh line and the typed line', () async {
    await host.terminal('far', typedLine: 'echo marker', title: 'A title', explanation: 'Some words');
    expect(frame.here, isEmpty);
    final (name, command, typed, title, explanation) = frame.on.single;
    expect(name, 'far');
    expect(command, sshConsoleCommand(far));
    expect(typed, 'echo marker');
    expect((title, explanation), ('A title', 'Some words'));
  });

  // Harm: the terminal on this computer is taken to another machine's, or stops working.
  test('a terminal on this computer is still this computer\'s own', () async {
    await host.terminal(machines.current.name, typedLine: 'echo marker');
    expect(frame.here, ['echo marker']);
    expect(frame.on, isEmpty);
  }, skip: Platform.isWindows ? 'this computer is a WSL distribution there, which this fleet does not list' : null);
}
