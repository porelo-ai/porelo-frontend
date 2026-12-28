// Linux only: it runs OpenSSH's own server as the person's account.
@Tags(<String>['linux'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/machine_setup.dart';
import 'package:porelo_frontend/src/app/setup_run.dart';

/// Harm: the wizard's terminal ends without a word where ssh refused, since ssh was told to say less.
void main() {
  const sshd = '/usr/sbin/sshd';
  late Directory home;

  setUp(() => home = Directory.systemTemp.createTempSync('ssh-errors'));
  tearDown(() => home.deleteSync(recursive: true));

  Future<int> freePort() async {
    final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = socket.port;
    await socket.close();
    return port;
  }

  /// What the wizard's own command for the vault says where its machine is at [port].
  Future<String> says(int port) async {
    final run = SetupRun(
      name: 'x',
      workUser: 'agent',
      setup: MachineSetup(home: home.path),
    );
    File('${home.path}/config').writeAsStringSync(
      'Host ${run.alias}\n  HostName 127.0.0.1\n  Port $port\n  BatchMode yes\n'
      '  StrictHostKeyChecking yes\n  IdentityAgent none\n  UserKnownHostsFile ${home.path}/known\n',
    );
    final [ssh, ...rest] = run.vaultCommand;
    expect(rest, containsAllInOrder(['-o', 'LogLevel=ERROR']));
    final ended = await Process.run(ssh, ['-F', '${home.path}/config', ...rest]);
    expect(ended.exitCode, 255);
    return '${ended.stdout}${ended.stderr}';
  }

  test('a refused connection is still said', () async {
    expect(await says(await freePort()), contains('Connection refused'));
  });

  test('a host key that is not the known one is still said', () async {
    for (final name in ['host', 'another']) {
      Process.runSync('ssh-keygen', ['-q', '-t', 'ed25519', '-N', '', '-f', '${home.path}/$name']);
    }
    final port = await freePort();
    final known = File('${home.path}/another.pub').readAsStringSync().split(' ').take(2).join(' ');
    File('${home.path}/known').writeAsStringSync('[127.0.0.1]:$port $known\n');
    File('${home.path}/sshd')
        .writeAsStringSync('Port $port\nListenAddress 127.0.0.1\nHostKey ${home.path}/host\nPidFile none\nUsePAM no\n');
    final server = await Process.start(sshd, ['-D', '-e', '-f', '${home.path}/sshd']);
    addTearDown(server.kill);
    await server.stderr.map(String.fromCharCodes).firstWhere((said) => said.contains('listening'));
    expect(await says(port), contains('REMOTE HOST IDENTIFICATION HAS CHANGED'));
  }, skip: File(sshd).existsSync() ? false : 'no OpenSSH server on this computer');
}
