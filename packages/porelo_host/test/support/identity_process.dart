import 'dart:io';

import 'package:porelo_host/porelo_host.dart';
import 'package:porelo_host/src/identity_commands.dart';

/// `keep-identity`, `show-code` and `bring-identity` with stand-ins for KeePassXC's command line, the first argument, and
/// ssh, the second.
Future<void> main(List<String> arguments) async {
  final [keepassxc, ssh, ...options] = arguments;
  final me = int.parse('${(await Process.run('/usr/bin/id', ['-u'])).stdout}'.trim());
  final code = await IdentityCommand.parse(
    options,
    ssh: ssh,
    keepassxc: () => ProgramPlace(keepassxc, from: Platform.environment['STAND_IN_FROM']!, owners: {me}),
  ).run();
  await stdout.flush();
  await stderr.flush();
  exit(code);
}
