@TestOn('linux')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/root_there.dart';
import 'package:porelo_frontend/src/app/wsl_there.dart';

/// How a command reaches root, with programs that stand in for ssh and sudo.
void main() {
  final asked = <List<String>>[];
  setUp(asked.clear);

  /// Runs what follows `sudo`'s own options, once it read the password as `sudo -S` does.
  Future<Process> standIn(List<String> command) {
    asked.add(command);
    if (command.first == 'sudo' && command.contains('-S')) {
      final inner = command.sublist(command.indexOf('sh'));
      return Process.start('sh', [
        '-c',
        r'read -r typed; [ "$typed" = marker ] || exit 1; exec "$@"',
        'sudo',
        ...inner,
      ]);
    }
    return Process.start('sh', command.sublist(command.indexOf('sh') + 1));
  }

  // Harm: the password shows in the list of processes, or ends up in the script that runs as root.
  test('a password goes on standard input alone, and what follows it reaches the command whole', () async {
    final there = RootThere(toRoot: ToRoot.sudoWithPassword, password: () => 'marker', start: standIn);
    final ran = await there.asRoot('cat', input: 'one\ntwo\n');
    expect((ran.exitCode, ran.stdout), (0, 'one\ntwo\n'));
    expect(asked.single, containsAllInOrder(['sudo', '-k', '-S']));
    expect(asked.single.join(' '), isNot(contains('marker')));
  });

  test('a wrong password ends without running anything', () async {
    final there = RootThere(toRoot: ToRoot.sudoWithPassword, password: () => 'other', start: standIn);
    expect((await there.asRoot('echo ran')).stdout, isEmpty);
  });

  test('each way to root is the one named, and following needs none', () async {
    for (final (way, first) in [(ToRoot.isRoot, 'sh'), (ToRoot.sudo, 'sudo')]) {
      asked.clear();
      final there = RootThere(toRoot: way, start: standIn);
      expect((await there.asRoot('echo marker')).stdout, 'marker\n');
      expect(asked.single.first, first);
      await there.asTheLogin('echo marker');
      expect(asked.last.first, 'sh');
    }
  });

  // Harm: a word of the command read by the far shell as something else than it is here.
  test('over ssh the command arrives as it was given, on a checked connection', () async {
    final there = RootThere(
      toRoot: ToRoot.isRoot,
      destination: 'rowan@203.0.113.10',
      start: (command) {
        asked.add(command);
        // What sshd does with it: the login's shell gets one line.
        return Process.start('sh', ['-c', command.last]);
      },
    );
    final ran = await there.asRoot(r'''printf '%s|' "it's" 'a  b' "$(echo '$x')"''');
    expect(ran.stdout, "it's|a  b|\$x|\n");
    expect(asked.single, containsAllInOrder(['StrictHostKeyChecking=yes', '--', 'rowan@203.0.113.10']));
  });

  // Harm: a command of the login's runs as root, or one of root's waits for a password `sudo` asks nobody for.
  test('in WSL the login and root are the ones wsl.exe runs a command as, and sudo is never asked', () async {
    final there = rootInWsl("rowan's Ubuntu", start: standIn);
    expect((await there.asTheLogin('echo marker')).stdout, 'marker\n');
    expect((await there.asRoot(r'read -r line; echo "$line"', input: 'one two\n')).stdout, 'one two\n');
    expect(asked, [
      ['wsl.exe', '-d', "rowan's Ubuntu", '--exec', 'sh', '-c', 'echo marker'],
      ['wsl.exe', '-d', "rowan's Ubuntu", '-u', 'root', '--exec', 'sh', '-c', r'read -r line; echo "$line"'],
    ]);
  });
}
