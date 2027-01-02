import 'dart:io';

import 'package:porelo_host/porelo_host.dart';

/// `porelo-host give-token` with stand-ins for KeePassXC's command line, the first argument, and ssh, the second.
///
/// The way to the first is looked at from its folder down, as belonging to this account: what the shipped command does
/// from the root down for the system's own.
Future<void> main(List<String> arguments) async {
  final [keepassxc, ssh, _, ...options] = arguments;
  hostLimits = LimitFactors.parse(Platform.environment['STAND_IN_LIMITS'] ?? '');
  final me = int.parse('${(await Process.run('/usr/bin/id', ['-u'])).stdout}'.trim());
  final code = await TokenGiver(
    GiveTokenRequest.parse(options),
    ssh: ssh,
    keepassxc: () => ProgramPlace(keepassxc, from: Platform.environment['STAND_IN_FROM']!, owners: {me}),
  ).run();
  await stdout.flush();
  await stderr.flush();
  exit(code);
}
