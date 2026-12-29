import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/machines.dart';

import '../support/world.dart';

/// Usage: the machine {'build'} is reached through a Host entry this window wrote
Future<void> theMachineIsReachedThroughAHostEntryThisWindowWrote(WidgetTester tester, String name) async {
  // What adding a further user leaves on this computer: the Host entry naming the key.
  final ssh = World.machines.setup.sshDirectory;
  Directory(ssh).createSync(recursive: true);
  final alias = 'porelo-$name';
  final key = '$ssh/$alias-agent';
  File(key).writeAsStringSync('a private key\n');
  File('$key.pub').writeAsStringSync('ssh-ed25519 AAAA $name\n');
  File('$ssh/config').writeAsStringSync('Host kept\n    HostName kept.example.test\n\n', mode: FileMode.append);
  await World.machines.setup.addHostEntry(alias: alias, host: '203.0.113.7', user: 'agents', keyFile: key);
  await World.machines.add(
    Machine(
      name: name,
      socketPath: Machine.endpointFor(name),
      host: alias,
      remoteSocket: '/run/user/1001/porelo/porelod.sock',
    ),
  );
  await World.settle(tester);
}
