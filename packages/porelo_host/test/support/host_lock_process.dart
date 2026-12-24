import 'dart:io';

import 'package:porelo_host/porelo_host.dart';

Future<void> main(List<String> arguments) async {
  final [directory, name, _, server, hold] = arguments;
  final run = HostRun(
    server: const GivenServer(address: '192.0.2.1', hostKey: 'ssh-ed25519 AAAA'),
    remote: _Remote(directory, name, hold == 'hold'),
    emit: (step) => writeHostStep(step, output: stdout, errors: stderr),
  );
  exitCode = await run.down(HostPlan(hostName: server, publicKey: ''));
}

/// Marks that the server was reached, and stays there until it is let go where told to hold.
class _Remote implements Remote {
  _Remote(this.directory, this.name, this.hold);
  final String directory;
  final String name;
  final bool hold;

  @override
  Future<RemoteResult> run(
    String host,
    String user,
    String command, {
    String? input,
    void Function(String line)? onLine,
  }) async {
    await File('$directory/$name-ssh').writeAsString(command, mode: FileMode.append);
    if (hold) {
      await (() async {
        while (!await File('$directory/release').exists()) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      })().timeout(const Duration(minutes: 2));
    }
    return const RemoteResult(0, '');
  }

  @override
  Future<RemoteResult> copy(String host, String user, String from, String to) async => run(host, user, 'copy');
}
