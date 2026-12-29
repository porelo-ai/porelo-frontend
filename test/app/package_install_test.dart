import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/package_install.dart';

import '../support/entry_process.dart';

const _server = Machine(name: 'build', socketPath: '/unused', host: 'bob@203.0.113.10', remoteSocket: '/run/p.sock');

Future<PackageInstall> _lookedAt(Machine machine) async {
  final install = PackageInstall(
    machine: machine,
    offered: const [],
    isThere: (_) async => false,
    inATerminal: (_, _) async => 0,
    record: (_, _) {},
    start: (command) async {
      final entry = EntryProcess(command);
      scheduleMicrotask(
        () => entry
          ..say('porelo-install 1001 bob\nID=debian\nVERSION_ID="13"\nNAME="Debian GNU/Linux"\n')
          ..end(0),
      );
      return entry;
    },
  );
  addTearDown(install.dispose);
  await install.look();
  return install;
}

void main() {
  // Harm: a server set up as root offers nothing to install, and the person does not learn what is missing.
  test('an account that may not install says which login is missing and where it is named', () async {
    final install = await _lookedAt(_server);
    expect(install.step, PackageInstallStep.notHere);
    expect(install.why, contains('may not install packages there. This window does not know the login'));
    expect(install.why, contains('Add a user… on its page'));
  });

  test('with that login known it is installed with it', () async {
    final install = await _lookedAt(_server.withRootLogin('root@203.0.113.10'));
    expect(install.step, PackageInstallStep.choosing);
    expect(install.why, isNull);
  });
}
