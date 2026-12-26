@Tags(<String>['linux', 'tool'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// `tool/lima_verdict.sh`, with stand-ins for `limactl` and `ssh` that answer as a runner does on which one thing failed.
///
/// Linux only: the job that calls it runs on macOS, and its Bash is held to what both have.
void main() {
  late Directory where;
  setUp(() => where = Directory.systemTemp.createTempSync('verdict-'));
  tearDown(() => where.deleteSync(recursive: true));

  void standIn(String name, String body) {
    final file = File('${where.path}/$name')..writeAsStringSync('#!/bin/bash\n$body');
    Process.runSync('chmod', ['755', file.path]);
  }

  /// The one line said where the window's VM is [vm] (null: never made) and each of the rest is as it should be, but for
  /// what is named; the commands `limactl` was given stand in `asked`.
  Future<String> verdict({
    String? vm = 'Running',
    bool lima = true,
    bool vmStarts = true,
    bool templateStarts = true,
    bool sshGetsIn = true,
    bool packages = true,
    bool source = true,
    bool daemonAnswers = true,
    bool daemonStarts = true,
    bool ranBefore = true,
    bool halfInstalled = false,
    String apt = 'E: Unable to locate package porelo',
    bool aptFetches = false,
    bool runnerReaches = true,
    List<String> marks = const ['setup-asked'],
    int most = 600,
  }) async {
    int code(bool good) => good ? 0 : 1;
    standIn('limactl', '''
echo "\$*" >> '${where.path}/asked'
case "\$*" in
  --version) exit ${code(lima)} ;;
  list*) ${vm == null ? 'true' : "echo 'another Stopped /a b/another'; echo 'porelo $vm ${where.path}/a folder/porelo'"} ;;
  start*template:*) exit ${code(templateStarts)} ;;
  start*) exit ${code(vmStarts)} ;;
esac
''');
    standIn('ssh', '''
[ "\$2" = '${where.path}/a folder/porelo/ssh.config' ] || exit 255
${sshGetsIn ? '' : 'exit 255'}
for said; do :; done
case "\$said" in
  true) exit 0 ;;
  'command -v porelo') exit ${code(packages)} ;;
  'test -e '*) exit ${code(source)} ;;
  *'dpkg --audit'*) exit ${code(!halfInstalled)} ;;
  *'--download-only'*) echo '$apt'; exit ${code(aptFetches)} ;;
  *'daemon connect'*) [ $daemonAnswers = true ] || [ -e '${where.path}/started' ] ;;
  *'start porelod'*) touch '${where.path}/started'; exit ${code(daemonStarts)} ;;
  *) exit 99 ;;
esac
''');
    standIn('curl', 'exit ${code(runnerReaches)}\n');
    final folder = Directory('${where.path}/a folder/porelo')..createSync(recursive: true);
    final log = File('${folder.path}/ha.stderr.log');
    ranBefore ? log.writeAsStringSync('it ran') : log.writeAsStringSync('');
    final marked = Directory('${where.path}/marks');
    if (marked.existsSync()) marked.deleteSync(recursive: true);
    for (final each in marks) {
      File('${marked.path}/$each').createSync(recursive: true);
    }
    final started = File('${where.path}/started');
    if (started.existsSync()) started.deleteSync();
    final result = await Process.run(
      'bash',
      ['tool/lima_verdict.sh', 'porelo'],
      environment: {
        'PATH': '${where.path}:${Platform.environment['PATH']}',
        'LIMA_TEST_MARKS': marked.path,
        'LIMA_VERDICT_MOST': '$most',
      },
    );
    expect(result.exitCode, 0, reason: '${result.stderr}');
    return (result.stdout as String).trim();
  }

  List<String> asked() => File('${where.path}/asked').readAsLinesSync();

  // Harm: a runner whose Lima is broken is taken for a fault of the window, and somebody looks for it in the code.
  test('Lima or the runner: Lima does not run, no VM of its own starts, or its own ssh does not get in', () async {
    expect(await verdict(lima: false), startsWith('Lima or the runner: '));
    expect(await verdict(vm: null, templateStarts: false), startsWith('Lima or the runner: '));
    expect(await verdict(vm: 'Stopped', vmStarts: false, templateStarts: false), startsWith('Lima or the runner: '));
    expect(await verdict(sshGetsIn: false), startsWith('Lima or the runner: '));
  });

  // Harm: a broken package or daemon of Porelo is looked for in the window, or the job is tried again for nothing.
  test('Porelo in the VM: its packages did not install, or its daemon does not start', () async {
    expect(await verdict(packages: false), startsWith('Porelo in the VM: '));
    expect(await verdict(packages: false, halfInstalled: true, aptFetches: true), startsWith('Porelo in the VM: '));
    expect(await verdict(daemonAnswers: false, daemonStarts: false), startsWith('Porelo in the VM: '));
  });

  // Harm: a runner that lost its network is taken for a broken package of Porelo, and the job is not tried again.
  test('Lima or the runner: the packages could not be reached, by the VM alone or by the runner too', () async {
    for (final said in const [
      'E: Failed to fetch http://security.ubuntu.com/a.deb  Temporary failure resolving security.ubuntu.com',
      'Cannot initiate the connection to storage.googleapis.com:443. - connect (101: Network is unreachable)',
    ]) {
      expect(
        await verdict(packages: false, apt: said),
        allOf(startsWith('Lima or the runner: '), contains('though the runner does')),
      );
      expect(
        await verdict(packages: false, apt: said, runnerReaches: false),
        allOf(startsWith('Lima or the runner: '), contains('nor does the runner')),
      );
    }
    expect(await verdict(packages: false, aptFetches: true), startsWith('Lima or the runner: '));
  });

  // Harm: a fault of the window is put down to the runner or to Porelo, so nobody mends it.
  test('the window: all the rest works', () async {
    expect(await verdict(), startsWith('The window: '));
    expect(await verdict(vm: 'Stopped', marks: ['setup-asked', 'vm-stopped']), startsWith('The window: '));
    expect(await verdict(daemonAnswers: false, marks: ['setup-asked', 'daemon-stopped']), startsWith('The window: '));
  });

  // Harm: the verdict starts what had failed, finds it well, and blames the window for a daemon or a VM that had gone.
  test('a daemon or a VM that nothing had stopped is not the window\'s, though it starts by hand', () async {
    expect(await verdict(daemonAnswers: false), startsWith('Porelo in the VM: '));
    expect(await verdict(vm: 'Stopped'), startsWith('Lima or the runner: '));
  });

  // Harm: with little time left, a VM of Lima's own is begun, and the job ends before it says anything.
  test('no VM of its own is begun where the time left is too short for one', () async {
    expect(await verdict(vm: null, most: 100), allOf(startsWith('Lima or the runner: '), contains('no time was left')));
    expect(asked().where((line) => line.contains('template:')), isEmpty);
  });

  // Harm: the window's own definition, or its own way in, breaks, and the verdict names Lima or Porelo for it.
  test('the window: what it left undone works without it', () async {
    expect(await verdict(vm: null), startsWith('The window: '));
    expect(await verdict(vm: 'Stopped', vmStarts: false), startsWith('The window: '));
    expect(await verdict(packages: false, source: false), startsWith('The window: '));
    // Made and never started; and Porelo installed, but `porelo setup`, which starts the daemon, never run.
    expect(await verdict(vm: 'Stopped', ranBefore: false), startsWith('The window: '));
    expect(await verdict(daemonAnswers: false, marks: []), startsWith('The window: '));
  });

  // Harm: the VM the logs are taken from is deleted with the one the verdict made.
  test('only the VM it made is deleted', () async {
    await verdict(vm: null);
    await verdict(vm: 'Stopped', vmStarts: false, templateStarts: false);
    expect(asked().where((line) => line.startsWith('delete')).toSet(), {'delete --force porelo-verdict'});
  });
}
