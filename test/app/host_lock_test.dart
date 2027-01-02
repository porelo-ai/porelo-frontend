import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/host_runs.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_host/porelo_host.dart';

import '../features/support/world.dart';
import '../support/host_organization.dart';

const _record = HostUpRecord(
  hostName: 'demo',
  givenAddress: '203.0.113.7',
  givenHostKey: hostKey,
  publicKey: '/keys/person.pub',
);

/// Refuses every lock with the number the system gave.
class _RefusedRuns extends HostRuns {
  _RefusedRuns(super.machines, this.number, {super.environment});

  final int number;

  @override
  Future<RandomAccessFile> openProjectLock(File file) async => _RefusedLock(number);
}

class _RefusedLock extends Fake implements RandomAccessFile {
  _RefusedLock(this.number);

  final int number;

  @override
  Future<RandomAccessFile> lock([FileLock mode = FileLock.exclusive, int start = 0, int end = -1]) =>
      Future.error(FileSystemException('lock failed', 'demo.lock', OSError('refused', number)));

  @override
  Future<void> close() async {}
}

void main() {
  late Directory scratch;
  late Settings settings;
  late Machines machines;
  late Map<String, String> environment;
  setUp(() async {
    scratch = await Directory.systemTemp.createTemp('host-lock-');
    environment = {'XDG_STATE_HOME': scratch.path, 'LOCALAPPDATA': scratch.path};
    settings = Settings(MemorySettingsStore());
    machines = Machines(settings, reach: (_) => FakeBackend(const []), tunnels: FakeTunnels());
  });
  tearDown(() async {
    machines.dispose();
    settings.dispose();
    await scratch.delete(recursive: true);
  });

  // Harm: a server whose setup runs in a terminal is shown with a system error, or is worked on by a second command.
  // The lock is a real one of another process, so each system answers with its own number.
  test('a lock another process holds says that a command runs, until that process ended', () async {
    final runs = HostRuns(machines, environment: environment);
    addTearDown(runs.dispose);
    final sdk = Platform.resolvedExecutable.split(RegExp(r'[/\\]bin[/\\]cache[/\\]')).first;
    final other = await Process.start('$sdk/bin/cache/dart-sdk/bin/dart${Platform.isWindows ? '.exe' : ''}', [
      'test/support/locked_host.dart',
      'hold',
      poreloHostProjectLock(HostPlan.lockNameFor('demo'), environment: environment),
    ]);
    addTearDown(() {
      other.kill();
      return other.exitCode;
    });
    expect(await other.stdout.transform(utf8.decoder).transform(const LineSplitter()).first, 'locked');
    expect(await runs.commandRuns('demo', _record), isTrue);
    await other.stdin.close();
    expect(await other.exitCode, 0);
    expect(await runs.commandRuns('demo', _record), isFalse);
  });

  // Harm: on a Mac a held lock reads as a system error, or on Linux a deadlock passes for a running command.
  test('each system has its own numbers for a held lock', () {
    expect(HostRuns.heldLockNumbers('macos'), unorderedEquals([13, 35]));
    expect(HostRuns.heldLockNumbers('linux'), unorderedEquals([11, 13]));
    expect(HostRuns.heldLockNumbers('windows'), unorderedEquals([32, 33]));
  });

  // Harm: a lock that cannot be read at all passes for a running command, and the person waits for nothing.
  test('any other failure of the lock is no running command', () async {
    // An input or output error everywhere, and the number a held lock has on another system.
    for (final number in [5, Platform.isMacOS ? 11 : 35]) {
      final runs = _RefusedRuns(machines, number, environment: environment);
      addTearDown(runs.dispose);
      await expectLater(runs.commandRuns('demo', _record), throwsA(isA<FileSystemException>()), reason: '$number');
    }
  });
}
