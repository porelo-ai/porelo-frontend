import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/machines.dart';

import '../support/e2e.dart';

/// Usage: no forward raised for the trial is left
///
/// Off the machine itself: no ssh process for the trial's socket, and no socket file. The socket is named as the
/// window names it, which on macOS may be cut short to a hash.
Future<void> noForwardRaisedForTheTrialIsLeft(WidgetTester tester) async {
  final socket = Machine.endpointFor('${E2e.triedName} trial');
  expect(
    FileSystemEntity.typeSync(socket, followLinks: false),
    FileSystemEntityType.notFound,
    reason: 'the trial left its socket $socket behind',
  );
  final ssh = Process.runSync('pgrep', <String>['-fl', '--', '-L ${RegExp.escape(socket)}:']);
  // 1 alone says that none runs; anything above is pgrep's own failure.
  expect(ssh.exitCode, 1, reason: 'no ssh forward for the trial may run: ${ssh.stdout}${ssh.stderr}');
}
