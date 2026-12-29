@TestOn('linux')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/add_machine.dart';
import 'package:porelo_frontend/src/app/connection_trial.dart' show Trial;
import 'package:porelo_frontend/src/app/machine_installer.dart';
import 'package:porelo_frontend/src/app/machines.dart' show Machine;
import 'package:porelo_frontend/src/app/root_there.dart' show ToRoot;

import '../features/support/world.dart' show FakeTunnels;

void main() {
  // Harm: on a server set up as root nothing that needs root ever works again, since the account that runs work has
  // neither sudo nor a password; or root answers in its place, and another daemon than the one added is tried.
  test('the machine added is watched as the account that runs work, and keeps the login it was set up with', () async {
    for (final (login, account) in [('root', 'agents'), ('rowan', 'rowan')]) {
      final adding = AddMachine()
        ..address = '203.0.113.10'
        ..login = login
        ..name = 'build'
        ..wantAgent('porelo-agent-pi', wanted: true);
      addTearDown(adding.dispose);
      final asked = <List<String>>[];
      final tried = <Machine>[];
      final install = MachineInstaller(
        trying: (machine) async {
          tried.add(machine);
          return const Trial(reached: false, words: '');
        },
        countKeyslots: (_) async => null,
        tunnels: FakeTunnels(),
        start: (command) {
          asked.add(command);
          return Process.start('sh', ['-c', 'cat > /dev/null; echo 1000']);
        },
      ).onMachine(adding, login: login, toRoot: login == 'root' ? ToRoot.isRoot : ToRoot.sudo, password: () => '');
      addTearDown(install.dispose);
      await install.goOn();
      asked.clear();

      final start = install.start!;
      await start.prepare();
      final numbers = asked.where((each) => each.last.contains('id -u'));
      expect(numbers.single[numbers.single.indexOf('--') + 1], '$account@203.0.113.10', reason: 'who was asked');
      await start.check();
      final machine = tried.single;
      expect((machine.host, machine.rootLogin), ('$account@203.0.113.10', '$login@203.0.113.10'));
      expect(machine.remoteSocket, '/run/user/1000/porelo/porelod.sock');
    }
  });

  // Harm: the setup left behind names a run that never started, or the name of the one before it is lost.
  test('a run whose name could not be kept is not named by the answers', () async {
    final adding = AddMachine()
      ..setupRun = (name: 'the one before', forWhat: 'there')
      ..keep = () async => throw const FileSystemException('No space left on device');
    addTearDown(adding.dispose);
    await expectLater(keepTheRun(adding, 'another', forWhat: 'there'), throwsA(isA<FileSystemException>()));
    expect(adding.setupRun?.name, 'the one before');
  });
}
