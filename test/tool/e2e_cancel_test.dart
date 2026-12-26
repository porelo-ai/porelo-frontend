// Linux only: it runs tool/e2e.sh in Bash and signals it.
@Tags(<String>['linux', 'tool'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Holds tool/e2e.sh to stopping with the build that runs it.
///
/// A cancelled build signals only its step's shell: what that shell started gets no signal and runs
/// on, driving a rented machine, until the runner kills the orphans at the job's end. So the script
/// stops its test when one of the processes that started it is gone, and on INT or TERM.
void main() {
  late Directory scratch;
  late Directory shims;

  setUp(() {
    scratch = Directory.systemTemp.createTempSync('e2e-cancel-');
    shims = Directory('${scratch.path}/bin')..createSync();
    // Stands in for the test run: says it started, and runs until it is stopped or told otherwise.
    final xvfbRun = File('${shims.path}/xvfb-run')
      ..writeAsStringSync(
        '#!/bin/sh\n'
        'echo \$\$ > "${scratch.path}/test.pid"\n'
        'if [ -n "\${E2E_FAKE_EXIT:-}" ]; then exit "\$E2E_FAKE_EXIT"; fi\n'
        'exec sleep 300\n',
      );
    Process.runSync('chmod', <String>['755', xvfbRun.path]);
  });

  tearDown(() {
    final pid = File('${scratch.path}/test.pid');
    if (pid.existsSync()) Process.killPid(int.parse(pid.readAsStringSync().trim()), ProcessSignal.sigkill);
    scratch.deleteSync(recursive: true);
  });

  Map<String, String> environment({String? exit}) => <String, String>{
    'PATH': '${shims.path}:${Platform.environment['PATH']}',
    'HOME': scratch.path,
    'PORELO_E2E_HOST': 'nobody@e2e.invalid',
    'PORELO_E2E_REMOTE_SOCKET': '/run/user/0/porelo/porelod.sock',
    'E2E_FAKE_EXIT': ?exit,
  };

  Future<int> started() async {
    final pid = File('${scratch.path}/test.pid');
    for (var i = 0; i < 100 && !(pid.existsSync() && pid.readAsStringSync().trim().isNotEmpty); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    expect(pid.existsSync(), isTrue, reason: 'the stand-in test run never started');
    return int.parse(pid.readAsStringSync().trim());
  }

  bool alive(int pid) => Process.runSync('kill', <String>['-0', '$pid']).exitCode == 0;

  Future<bool> goneWithin(int pid, Duration limit) async {
    final until = DateTime.now().add(limit);
    while (DateTime.now().isBefore(until)) {
      if (!alive(pid)) return true;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    return !alive(pid);
  }

  test('the test stops within seconds once the shell that started the script is gone', () async {
    // The step's shell of a cancelled build: it ends, and nothing below it is signalled.
    final step = await Process.start(
      'bash',
      <String>['-c', 'tool/e2e.sh & wait'],
      environment: environment(),
      includeParentEnvironment: false,
    );
    final test = await started();
    step.kill(ProcessSignal.sigkill);
    expect(
      await goneWithin(test, const Duration(seconds: 5)),
      isTrue,
      reason: 'the test run $test was still running 5 s after the shell that started it ended',
    );
  });

  test('the test stops within seconds when the script is told TERM', () async {
    final script = await Process.start(
      'tool/e2e.sh',
      <String>[],
      environment: environment(),
      includeParentEnvironment: false,
    );
    final test = await started();
    script.kill();
    expect(
      await goneWithin(test, const Duration(seconds: 5)),
      isTrue,
      reason: 'the test run $test was still running 5 s after the script was told TERM',
    );
    expect(
      await script.exitCode.timeout(const Duration(seconds: 5)),
      130,
      reason: 'a stopped run exits 130, never as a pass',
    );
  });

  // A user namespace with sub-ids needs an /etc/subuid entry, newuidmap and user namespaces allowed (AppArmor may
  // forbid them); where they are missing the case says so as its skip, never as a pass.
  // The starter's own step, since a namespace can be made where no sub-id is mapped for the account to become.
  final namespace = Process.runSync('unshare', <String>[
    '--user',
    '--map-auto',
    '--map-root-user',
    'setpriv',
    '--reuid=1',
    '--regid=1',
    '--clear-groups',
    'true',
  ]);
  test(
    'the test runs on while a starter lives that the script may not signal',
    skip: namespace.exitCode == 0
        ? false
        : 'this machine makes no user namespace with sub-ids: ${'${namespace.stderr}'.trim()}',
    () async {
      // Over ssh the chain of starters holds root's sshd processes, which refuse a signal while they live. Here the
      // starter is a shell of another user id, a sub-id in a user namespace, and the script runs below it as this
      // user with no capability, so it may not signal that shell either. The test may not signal that shell; it ends
      // when the script ends, which the stand-in's end in tearDown brings about.
      const dropToThisUser = <String>[
        'setpriv',
        '--reuid=0',
        '--regid=0',
        '--clear-groups',
        '--inh-caps=-all',
        '--securebits=+noroot,+noroot_locked',
      ];
      final step = await Process.start(
        'unshare',
        <String>[
          '--user',
          '--map-auto',
          '--map-root-user',
          'setpriv',
          '--reuid=1',
          '--regid=1',
          '--clear-groups',
          '--inh-caps=+setuid,+setgid,+setpcap',
          '--ambient-caps=+setuid,+setgid,+setpcap',
          'sh',
          '-c',
          '"\$@"; echo "starter: \$(id -u)"',
          'starter',
          ...dropToThisUser,
          '${Directory.current.path}/tool/e2e.sh',
        ],
        environment: environment(),
        includeParentEnvironment: false,
      );
      final said = StringBuffer();
      step.stdout.transform(const SystemEncoding().decoder).listen(said.write);
      step.stderr.transform(const SystemEncoding().decoder).listen(said.write);
      final test = await started();
      await Future<void>.delayed(const Duration(seconds: 3));
      expect(alive(test), isTrue, reason: 'the test run was stopped while its starter lived: $said');
      // The test run is ended; the script ends with it and the starter after it.
      Process.killPid(test, ProcessSignal.sigkill);
      expect(await step.exitCode.timeout(const Duration(seconds: 10)), 0, reason: '$said');
      expect(said.toString(), contains('starter: 1'), reason: 'the starter ran as another user id: $said');
    },
  );

  test('a run that ends by itself passes its exit code on', () async {
    final script = await Process.start(
      'tool/e2e.sh',
      <String>[],
      environment: environment(exit: '3'),
      includeParentEnvironment: false,
    );
    expect(await script.exitCode.timeout(const Duration(seconds: 20)), 3);
  });

  // Harm: on macOS, which has no setsid and no Xvfb, the run never starts, looks for its sockets in a folder the window
  // refuses, or goes on driving a rented machine after its build was cancelled.
  test('on macOS the run gets its own group and socket folder, and goes with a cancelled build', () async {
    void shim(String name, String body) {
      File('${shims.path}/$name').writeAsStringSync('#!/bin/sh\n$body');
      Process.runSync('chmod', <String>['755', '${shims.path}/$name']);
    }

    shim('uname', 'echo Darwin\n');
    shim('setsid', 'exit 127\n');
    shim('xvfb-run', 'exit 127\n');
    shim(
      'flutter',
      'echo "\$*|\${XDG_RUNTIME_DIR-none}|\$XDG_CACHE_HOME" > "${scratch.path}/ran"\n'
          'echo \$\$ > "${scratch.path}/test.pid"\nexec sleep 300\n',
    );
    final script = await Process.start('bash', <String>['tool/e2e.sh'], environment: environment());
    final test = await started();

    final [arguments, runtime, cache] = File('${scratch.path}/ran').readAsStringSync().trim().split('|');
    expect(arguments, contains('-d macos'));
    expect(runtime, 'none');
    expect(cache, matches('^${RegExp.escape(scratch.path)}/\\.pe2e\\.[^/]+/cache\$'));

    script.kill();
    expect(await goneWithin(test, const Duration(seconds: 10)), isTrue);
    expect(await script.exitCode, 130);
    expect(Directory(File(cache).parent.path).existsSync(), isFalse);
  });
}
