@Tags(<String>['linux', 'tool'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// `tool/watched.sh`, as the Windows workflow runs each half of the tests under it: a command that goes quiet is
/// ended with everything it started, and says where it stood; one that ends keeps its own status and its whole output.
///
/// Linux only: a Bash tool.
void main() {
  late Directory where;
  setUp(() => where = Directory.systemTemp.createTempSync('watched-'));
  tearDown(() => where.deleteSync(recursive: true));

  Future<ProcessResult> watched(int quiet, List<String> command) => Process.run(
    'bash',
    ['tool/watched.sh', '${where.path}/out.log', '$quiet', '--', ...command],
    environment: const {'WATCHED_EVERY': '1'},
  );

  // Harm: a test that never ends holds the runner until its bound, and nothing names it.
  test('a command that goes quiet is ended with what it started, and its last lines are said', () async {
    final child = '${where.path}/child.pid';
    final waited = Stopwatch()..start();
    final result = await watched(2, [
      'bash',
      '-c',
      'echo marker; sleep 300 & echo \$! > "\$1"; wait',
      'watched',
      child,
    ]);

    expect(result.exitCode, 124, reason: '${result.stderr}');
    expect(waited.elapsed, lessThan(const Duration(seconds: 60)));
    expect(result.stdout, contains('No output for 2 seconds'));
    expect(result.stdout, contains('marker'));
    final pid = File(child).readAsStringSync().trim();
    expect(Directory('/proc/$pid').existsSync(), isFalse, reason: 'the process the command started is ended too');
  });

  // Harm: a test that keeps talking takes the time in which its job says why it failed and keeps its logs.
  test('a command that keeps printing is ended after the most it may take', () async {
    final waited = Stopwatch()..start();
    final result = await Process.run(
      'bash',
      [
        'tool/watched.sh',
        '${where.path}/out.log',
        '100',
        '--',
        'bash',
        '-c',
        'for i in {1..40}; do echo marker; sleep 1; done',
      ],
      environment: const {'WATCHED_EVERY': '1', 'WATCHED_MOST': '3'},
    );

    expect(result.exitCode, 124, reason: '${result.stderr}');
    expect(waited.elapsed, lessThan(const Duration(seconds: 20)));
    expect(result.stdout, contains('Not done after 3 seconds'));
  });

  // Harm: a red half shown as green, or its output lost from the file the workflow keeps.
  test('a command that ends keeps its status and its whole output', () async {
    final result = await watched(30, ['bash', '-c', 'echo marker; exit 3']);

    expect(result.exitCode, 3);
    expect(File('${where.path}/out.log').readAsStringSync(), 'marker\n');
    expect(result.stdout, contains('marker'));
  });

  test('wrong arguments are refused with the usage', () async {
    final result = await Process.run('bash', ['tool/watched.sh', '${where.path}/out.log', 'soon', '--', 'true']);

    expect(result.exitCode, 2);
    expect(result.stderr, contains('usage: tool/watched.sh'));
  });
}
