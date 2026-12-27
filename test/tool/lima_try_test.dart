@Tags(<String>['linux', 'tool'])
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

import '../../integration_test/support/e2e.dart' show aFrame;

/// What the nightly job against a Lima VM does around its test: `tool/lima_try.sh`, `tool/lima_evidence.sh`,
/// `tool/lima_within.sh` and `tool/lima_outside.sh`, with stand-ins for `limactl` and `ssh`.
///
/// Linux only: the job that calls them runs on macOS, and their Bash is held to what both have.
void main() {
  final tools = '${Directory.current.path}/tool';
  late Directory where;
  setUp(() => where = Directory.systemTemp.createTempSync('lima-try-'));
  tearDown(() => where.deleteSync(recursive: true));

  void standIn(String name, String body) {
    final file = File('${where.path}/bin/$name')
      ..createSync(recursive: true)
      ..writeAsStringSync('#!/bin/bash\n$body');
    Process.runSync('chmod', ['755', file.path]);
  }

  // Notes how it was called, then runs the command it was given, as the Mac's own does.
  setUp(() => standIn('caffeinate', 'echo "caffeinate \$1" >> "\$HOME/awake"; shift; exec "\$@"\n'));

  /// A VM that runs and whose daemon does not answer until it is started; every call is noted in `asked`, in order.
  void aVmWhoseDaemonIsDown() {
    final vm = Directory('${where.path}/.lima/porelo')..createSync(recursive: true);
    File('${vm.path}/ssh.config').writeAsStringSync('');
    File('${vm.path}/ha.stderr.log').writeAsStringSync('it ran');
    File('${vm.path}/user').writeAsStringSync("Lima's private key");
    standIn('limactl', '''
echo "limactl \$1" >> '${where.path}/asked'
[ "\$*" != 'list --format {{.Name}} {{.Status}} {{.Dir}}' ] || echo 'porelo Running ${vm.path}'
''');
    standIn('ssh', '''
for said; do :; done
echo "ssh \$said" | head -n 1 >> '${where.path}/asked'
case "\$said" in
  *journalctl*) if [ -e '${where.path}/started' ]; then echo 'started again'; else echo 'it was down'; fi ;;
  *'daemon connect'*) [ -e '${where.path}/started' ] ;;
  *'start porelod'*) touch '${where.path}/started' ;;
esac
''');
  }

  Future<ProcessResult> run(String script, List<String> arguments, {Map<String, String> environment = const {}}) =>
      Process.run(
        'bash',
        ['$tools/$script', ...arguments],
        workingDirectory: where.path,
        environment: {
          'PATH': '${where.path}/bin:${Platform.environment['PATH']}',
          'HOME': where.path,
          'WATCHED_EVERY': '1',
          'GITHUB_STEP_SUMMARY': '${where.path}/summary.md',
          ...environment,
        },
      );

  String kept(String file) => File('${where.path}/build/lima-logs/$file').readAsStringSync();

  // Harm: the verdict starts a daemon that was down, and the log kept after it shows one that runs.
  test('what tells why is kept before the verdict starts anything', () async {
    aVmWhoseDaemonIsDown();
    final ran = await run('lima_try.sh', [
      '900',
      '--',
      'bash',
      '-c',
      'touch "\$LIMA_TEST_MARKS/setup-asked"; echo marker; exit 1',
    ]);

    expect(ran.exitCode, 1, reason: '${ran.stderr}');
    expect(ran.stdout, contains('::error title=Porelo in the VM::'));
    expect(kept('try-1/porelod.log'), 'it was down\n');
    expect(kept('try-1/test.log'), contains('marker'));
    expect(kept('verdict.txt'), startsWith('Porelo in the VM: '));
    expect(
      Directory('${where.path}/build/lima-logs/try-1').listSync().map((each) => each.path.split('/').last).toSet(),
      {
        'ha.stderr.log', 'porelod.log', 'test.log', 'vms.txt', //
      },
    );
  });

  // Harm: a program that was slow to start cannot be told from one that ended; or what is kept hands out a secret.
  test(
    'the journal of the account and the times of the starts are kept, and nothing that looks like a secret',
    () async {
      aVmWhoseDaemonIsDown();
      // Put together here, so no file of this repository holds what a scanner takes for a secret.
      final secrets = [
        ['gh', 'p_', 'a1B2' * 9].join(),
        ['github', '_pat_', 'a1B2' * 9].join(),
        'aB3' * 14,
        'hunter2',
        'pa55',
        'correcthorse',
        ['MII', 'kept'].join('line'),
      ];
      final digest = 'd21bb750' * 8;
      File('${where.path}/said').writeAsStringSync('''
porelod listening
== starts.txt
porelo: 0.06
== journal.log
porelo[7]: image untag $digest
porelo[7]: pushed with ${secrets[0]} and ${secrets[1]}
porelo[7]: Authorization: Bearer ${secrets[2]}
porelo[7]: GET https://someone:${secrets[3]}@forge.example/x
porelo[7]: password=${secrets[4]} for the vault
porelo[7]: sent Basic ${secrets[5]}
-----BEGIN ${'PRIVATE'} KEY-----
${secrets[6]}
-----END ${'PRIVATE'} KEY-----
porelo[7]: the end
''');
      standIn('ssh', "cat '${where.path}/said'");
      File('${where.path}/.lima/porelo/serial.log').writeAsStringSync('it booted\ntoken=${secrets[4]}\n');
      final ran = await run('lima_evidence.sh', ['porelo', 'build/lima-logs']);

      expect(ran.exitCode, 0, reason: '${ran.stderr}');
      expect(kept('serial.log'), allOf(startsWith('it booted\n'), isNot(contains(secrets[4]))));
      expect(kept('porelod.log'), 'porelod listening\n');
      expect(kept('starts.txt'), 'porelo: 0.06\n');
      final journal = kept('journal.log');
      expect(journal, allOf(contains(digest), contains('@forge.example/x'), contains('the end')));
      for (final secret in secrets) {
        expect(journal, isNot(contains(secret)));
      }
    },
  );

  // Harm: a long journal is kept without its beginning, where the slow start was.
  test('all of a long journal is kept', () async {
    aVmWhoseDaemonIsDown();
    standIn('journalctl', 'seq 60000');
    standIn('systemctl', ':');
    standIn('systemd-analyze', ':');
    standIn('ssh', 'for said; do :; done; exec bash -c "\$said"');
    await run('lima_evidence.sh', ['porelo', 'build/lima-logs']);
    final lines = kept('journal.log').split('\n');
    expect(lines.first, '1');
    expect(lines, contains('60000'));
  });

  // Harm: a VM that says no word leaves an empty file, and nobody sees that it could not be asked.
  test('a VM that cannot be reached is said in the daemon\'s log', () async {
    aVmWhoseDaemonIsDown();
    standIn('ssh', 'exit 255');
    await run('lima_evidence.sh', ['porelo', 'build/lima-logs']);
    expect(kept('porelod.log'), contains('ended with 255 0 0'));
  });

  // Harm: the steps that fail for want of the VM hide the one that did not make it.
  test('the verdict names the first step that failed', () async {
    aVmWhoseDaemonIsDown();
    final ran = await run('lima_try.sh', [
      '900',
      '--',
      'bash',
      '-c',
      'printf "OK a the VM\\nFAIL b the setup: apt ended with 100\\nFAIL c another: no VM\\n" > "\$PORELO_STORY_STEPS"; exit 1',
    ]);
    final said = (ran.stdout as String).split('\n').singleWhere((line) => line.startsWith('::error title='));
    expect(said, allOf(contains('b the setup: apt ended with 100'), isNot(contains('another'))));
  });

  // Harm: the app ends during the test, nothing keeps why, and the missing VM is named as the fault.
  test('an app that ended during the test is named, and what the Mac wrote of it is kept', () async {
    aVmWhoseDaemonIsDown();
    final reports = Directory('${where.path}/Library/Logs/DiagnosticReports')..createSync(recursive: true);
    File('${reports.path}/porelo_frontend-before.ips')
      ..writeAsStringSync('an earlier one')
      ..setLastModifiedSync(DateTime.now().subtract(const Duration(hours: 1)));
    standIn('log', 'echo "asked \$*"\n');
    final ran = await run('lima_try.sh', [
      '900',
      '--',
      'bash',
      '-c',
      'echo "00:11 +0: the window makes a VM - did not complete [E]"; '
          '(sleep 3; echo why > "\$HOME/Library/Logs/DiagnosticReports/porelo_frontend-now.ips"; '
          'echo other > "\$HOME/Library/Logs/DiagnosticReports/Finder-now.ips") & exit 1',
    ]);

    expect(ran.exitCode, 1, reason: '${ran.stderr}');
    expect(ran.stdout, contains('::error title=The window::its app ended during the test'));
    expect(kept('try-1/porelo_frontend-now.ips'), 'why\n');
    expect(kept('try-1/app.log'), contains('porelo_frontend'));
    final names = Directory('${where.path}/build/lima-logs/try-1').listSync().map((each) => each.path.split('/').last);
    expect(names, isNot(anyOf(contains('Finder-now.ips'), contains('porelo_frontend-before.ips'))));
    expect(File('${where.path}/started').existsSync(), isFalse, reason: 'no verdict on the VM is needed then');
  });

  // Harm: a failed step leaves no picture, or one with the passphrase in it.
  test('a test that asks gets a picture of the screen, and none while a passphrase is typed', () async {
    standIn('limactl', 'exit 1\n');
    standIn('screencapture', 'echo picture > "\$2"\n');
    await run('lima_try.sh', [
      '900',
      '--',
      'bash',
      '-c',
      r'''
d=$PORELO_REHEARSAL_SHOTS
asked() { touch "$d/$1.ask"; for i in {1..20}; do [ -e "$d/$1.ask" ] || return 0; sleep 1; done; }
asked shown; touch "$LIMA_TEST_MARKS/typing"; asked hidden; exit 1''',
    ]);
    expect(kept('try-1/shown.png'), 'picture\n');
    expect(File('${where.path}/build/lima-logs/try-1/hidden.png').existsSync(), isFalse);
  });

  // Harm: the Mac's display sleeps, the window gets no frame, and nothing tells it from a fault of the app.
  test('the Mac is kept awake, and a window without a frame is named with how the Mac stood', () async {
    standIn('limactl', 'exit 1\n');
    standIn('screencapture', 'echo picture > "\$2"\n');
    standIn('pmset', 'echo "Display is turned off, password=hunter2 (\$2)"\n');
    standIn('sample', 'echo "Call graph of \$1"\n');
    final ran = await run('lima_try.sh', [
      '900',
      '--',
      'bash',
      '-c',
      'echo "no frame came to the window within 60 s"; '
          r'for i in {1..20}; do [ -e "$PORELO_REHEARSAL_SHOTS/still.png" ] && break; sleep 1; done; exit 1',
    ]);
    expect(File('${where.path}/awake').readAsLinesSync(), ['caffeinate -dimsu']);
    expect(ran.stdout, contains('::error title=Not told::the Mac gave the window no frame'));
    expect(kept('try-1/still.png'), 'picture\n');
    expect(kept('try-1/sample.txt'), 'Call graph of porelo_frontend\n');
    expect(
      kept('try-1/power.log'),
      allOf(contains('(assertions)'), contains('Display is turned off'), isNot(contains('hunter2'))),
    );
  });

  // Harm: the test ends at once, and what would tell why is cut off while the verdict still names it.
  for (final after in ['0', '3']) {
    test('a test that ends $after s after it missed a frame leaves all of how the Mac stood', () async {
      standIn('limactl', 'exit 1\n');
      standIn('screencapture', 'sleep 1; echo picture > "\$2"\n');
      standIn('pmset', 'echo "Display is turned off (\$2)"\n');
      standIn('sample', 'sleep 4; echo "Call graph of \$1"\n');
      await run('lima_try.sh', [
        '900',
        '--',
        'bash',
        '-c',
        'echo "no frame came to the window within 60 s"; sleep $after; exit 1',
      ]);
      expect(kept('try-1/sample.txt'), 'Call graph of porelo_frontend\n');
      expect(kept('try-1/power.log'), contains('(log)'));
      expect(kept('try-1/still.png'), 'picture\n');
    });
  }

  // Harm: a test that says nothing is ended, and what it waited for is gone with it.
  test('a test that stands still without a word leaves how the Mac stood, and no picture of a passphrase', () async {
    standIn('limactl', 'exit 1\n');
    standIn('screencapture', 'echo picture > "\$2"\n');
    standIn('pmset', 'echo "Display is on"\n');
    standIn('sample', 'echo "Call graph"\n');
    await run(
      'lima_try.sh',
      ['900', '--', 'bash', '-c', r'touch "$LIMA_TEST_MARKS/typing"; sleep 8; exit 1'],
      environment: {'LIMA_TEST_STILL': '3'},
    );
    expect(kept('try-1/sample.txt'), 'Call graph\n');
    expect(File('${where.path}/build/lima-logs/try-1/still.png').existsSync(), isFalse);
  });

  // Harm: the test waits for a frame without end, or says it in words the script does not know.
  test('a frame that does not come fails the step in the words the script looks for', () async {
    final looked = RegExp("grep -q '([^']+)' \"\\\$1/test.log\"")
        .firstMatch(File('tool/lima_try.sh').readAsStringSync())![1]!;
    await expectLater(
      aFrame(() => Completer<void>().future, within: const Duration(milliseconds: 20)),
      throwsA(isA<TestFailure>().having((failed) => failed.message, 'message', contains(looked))),
    );
    await aFrame(() async {});
  });

  // Harm: a second try begun without the time for one ends red for the clock, and hides why the first failed.
  test('a fault of the runner is tried once more, only where time for a whole try is left', () async {
    standIn('limactl', 'exit 1\n');
    const counting = ['--', 'bash', '-c', 'echo tried >> tries; exit 1'];
    final short = await run('lima_try.sh', ['900', ...counting]);
    expect(short.stdout, contains('::error title=Lima or the runner::'));
    expect(File('${where.path}/tries').readAsLinesSync(), hasLength(1));

    final long = await run('lima_try.sh', ['2560', ...counting]);
    expect(long.exitCode, 1);
    expect(long.stdout, contains('::notice title=Lima or the runner::'));
    expect(File('${where.path}/tries').readAsLinesSync(), hasLength(3));
  });

  // Harm: a green test shown red, or tried again.
  test('a test that passes is the end of it', () async {
    final ran = await run('lima_try.sh', ['900', '--', 'true']);
    expect(ran.exitCode, 0, reason: '${ran.stdout}${ran.stderr}');
    expect(File('${where.path}/build/lima-logs/verdict.txt').existsSync(), isFalse);
  });

  // Harm: a way into the VM that stops answering, or what it started, holds the job until nothing is kept or said.
  test('a command past its time is ended with what it started', () async {
    final waited = Stopwatch()..start();
    final ran = await Process.run('bash', [
      '-c',
      '. "\$1/lima_within.sh"; within 2 bash -c \'sleep 300 & echo \$!; wait\'',
      'within',
      tools,
    ]);

    expect(ran.exitCode, 124, reason: '${ran.stderr}');
    expect(waited.elapsed, lessThan(const Duration(seconds: 30)));
    expect(Directory('/proc/${(ran.stdout as String).trim()}').existsSync(), isFalse);
    final status = await Process.run('bash', [
      '-c',
      '. "\$1/lima_within.sh"; within 9 bash -c "exit 7"',
      'within',
      tools,
    ]);
    expect(status.exitCode, 7);
  });

  // Harm: Lima's archive is another one than the pinned, and the job is red without saying whose fault it is.
  test('a failure before the test names its culprit, and one the test named is not named again', () async {
    Future<String> outside(Map<String, String> outcomes) async =>
        (await run('lima_outside.sh', const [], environment: outcomes)).stdout as String;

    expect(await outside({'LIMA': 'failure'}), startsWith('::error title=Lima or the runner::'));
    expect(await outside({'LIMA': 'success', 'WORKS': 'failure'}), startsWith('said already: '));
    File('${where.path}/build/lima-logs/verdict.txt').deleteSync();
    expect(await outside({'LIMA': 'success', 'SERVED': 'failure'}), startsWith('::error title=The window::'));
    File('${where.path}/build/lima-logs/verdict.txt').deleteSync();
    aVmWhoseDaemonIsDown();
    expect(await outside({'WORKS': 'failure'}), startsWith('::error title=Not told::'));
    expect(kept('ended/porelod.log'), 'it was down\n');
  });

  // Harm: a step before the test takes so long that the job ends before a failure is explained and its logs are kept.
  test('the limits of its steps fit into the job', () {
    final nightly = loadYaml(File('.github/workflows/lima.yml').readAsStringSync()) as YamlMap;
    final job = (nightly['jobs'] as YamlMap)['lima'] as YamlMap;
    final steps = (job['steps'] as YamlList).cast<YamlMap>();
    final limits = [for (final step in steps) step['timeout-minutes'] as int];
    expect(limits.reduce((a, b) => a + b), lessThanOrEqualTo(job['timeout-minutes'] as int));
    final works = steps.firstWhere((step) => step['id'] == 'works');
    final seconds = int.parse(RegExp(r'lima_try\.sh (\d+)').firstMatch(works['run'] as String)![1]!);
    expect(seconds, lessThan((works['timeout-minutes'] as int) * 60));
  });
}
