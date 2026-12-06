@Tags(<String>['linux', 'tool'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// `tool/unit_tests.sh`, run as the build runs it: the app's tests are split over parallel jobs, and a file no share
/// holds, or one a share lists but does not give flutter test, is a test that never runs while the build stays green.
///
/// Linux only: a Bash tool.
void main() {
  Future<ProcessResult> share(List<String> arguments) =>
      Process.run('bash', ['tool/unit_tests.sh', '--list', ...arguments]);

  List<String> lines(ProcessResult result) => (result.stdout as String).split('\n').where((l) => l.isNotEmpty).toList();

  // Every file a bare `flutter test` finds, listed here and not by the tool.
  final everyFile = {
    for (final entry in Directory('test').listSync(recursive: true))
      if (entry is File && entry.path.endsWith('_test.dart')) entry.path.replaceAll(r'\', '/'),
  };

  test('the test files are listed from every folder', () {
    // Without these the comparisons below could pass over an empty or a shallow listing.
    expect(everyFile, containsAll(['test/tool/unit_tests_test.dart', 'test/features/task_creation_test.dart']));
    expect(everyFile.length, greaterThan(400));
  });

  for (final count in [1, 2, 3, 4]) {
    test('$count shares together hold every test file once, each about as many', () async {
      final shares = [
        for (var index = 0; index < count; index++) await share(['$index', '$count']),
      ];
      for (final result in shares) {
        expect(result.exitCode, 0, reason: '${result.stderr}');
      }
      final held = [for (final result in shares) ...lines(result)];
      expect(held.toSet(), everyFile, reason: 'every test file belongs to a share');
      expect(held, hasLength(everyFile.length), reason: 'no test file belongs to two shares');
      for (final result in shares) {
        expect(lines(result).length, inInclusiveRange(everyFile.length ~/ count, everyFile.length ~/ count + 1));
      }
    });
  }

  test('refuses an index outside the shares, a count missing or a leading zero, with no file named', () async {
    for (final arguments in [
      <String>[],
      ['3', '3'],
      ['-1', '3'],
      ['0', '0'],
      ['1'],
      ['0', ''],
      ['0', '3', 'more'],
      ['one', '3'],
      ['08', '10'],
      ['010', '12'],
      ['0', '03'],
    ]) {
      final result = await share(arguments);
      expect(result.exitCode, 2, reason: 'refuses $arguments');
      expect(result.stdout, isEmpty, reason: 'names no file for $arguments');
      expect(result.stderr, contains('usage'), reason: 'says why for $arguments');
    }
  });

  test('refuses a share that would hold no file, since flutter test given none runs them all', () async {
    final result = await share(['${everyFile.length}', '${everyFile.length + 1}']);
    expect(result.exitCode, 1);
    expect(result.stdout, isEmpty);
    expect(result.stderr, contains('no test file'));
  });

  group('a run', () {
    late Directory scratch;

    /// Puts an executable [name] holding [script] first on the run's PATH.
    void standIn(String name, String script) {
      final file = File('${scratch.path}/bin/$name')
        ..createSync(recursive: true)
        ..writeAsStringSync('#!/bin/sh\n$script\n');
      Process.runSync('chmod', ['755', file.path]);
    }

    // The tool in a tree of its own, so a run neither reads nor deletes this checkout's results.
    const tree = ['test/a_test.dart', 'test/b_test.dart', 'test/c_test.dart', 'test/deep/d_test.dart', 'test/e.dart'];

    setUp(() {
      scratch = Directory.systemTemp.createTempSync('porelo-unit-tests-');
      File('tool/unit_tests.sh')
          .copySync((File('${scratch.path}/tool/unit_tests.sh')..createSync(recursive: true)).path);
      for (final path in tree) {
        File('${scratch.path}/$path').createSync(recursive: true);
      }
      // A flutter that writes the arguments it was given, one a line, and ends as the test asks.
      standIn('flutter', 'printf "%s\\n" "\$@" > "$_given"\nexit "\${FLUTTER_EXIT:-0}"');
    });

    tearDown(() => scratch.deleteSync(recursive: true));

    Future<ProcessResult> run(List<String> arguments, {String exit = '0'}) => Process.run(
      'bash',
      ['${scratch.path}/tool/unit_tests.sh', ...arguments],
      environment: {'PATH': '${scratch.path}/bin:${Platform.environment['PATH']}', 'FLUTTER_EXIT': exit},
    );

    File given() => File('${scratch.path}/bin/given');

    test('gives flutter test the share\'s files with the filter and the report the build reads', () async {
      final result = await run(['1', '2']);
      expect(result.exitCode, 0, reason: '${result.stderr}');
      expect(given().readAsLinesSync(), [
        'test',
        '--no-pub',
        '--exclude-tags=repo || tool || live',
        '--file-reporter=json:build/test-results.json',
        'test/b_test.dart',
        'test/deep/d_test.dart',
      ]);
    });

    test('ends as flutter test ends, so a red share is a red job', () async {
      final result = await run(['0', '2'], exit: '3');
      expect(result.exitCode, 3);
    });

    test('leaves no earlier run\'s results to be read as its own', () async {
      final earlier = File('${scratch.path}/build/test-results.json')
        ..createSync(recursive: true)
        ..writeAsStringSync('{"type":"done","success":true}\n');
      final result = await run(['0', '1']);
      expect(result.exitCode, 0, reason: '${result.stderr}');
      expect(earlier.existsSync(), isFalse);
    });

    test('gives the options after -- in place of the filter and the report, and the share\'s files', () async {
      final result = await run(['0', '2', '--', '--exclude-tags', 'linux || repo', '--concurrency', '1']);
      expect(result.exitCode, 0, reason: '${result.stderr}');
      expect(given().readAsLinesSync(), [
        'test',
        '--no-pub',
        '--exclude-tags',
        'linux || repo',
        '--concurrency',
        '1',
        'test/a_test.dart',
        'test/c_test.dart',
      ]);
    });

    test('runs nothing for an index outside the shares, or a -- with no option, which would leave no filter', () async {
      for (final arguments in [
        ['2', '2'],
        ['2', '2', '--', '--concurrency', '1'],
        ['0', '2', '--'],
        ['0', '--', '--concurrency', '1'],
        ['--list', '0', '2', '--', '--concurrency', '1'],
      ]) {
        final result = await run(arguments);
        expect(result.exitCode, 2, reason: 'refuses $arguments');
        expect(result.stdout, isEmpty, reason: 'names no file for $arguments');
        expect(given().existsSync(), isFalse, reason: 'runs no flutter for $arguments');
      }
    });

    test('runs nothing when the listing fails part way, rather than the part it got', () async {
      standIn('find', 'echo test/a_test.dart\necho test/b_test.dart\nexit 1');
      final result = await run(['0', '1']);
      expect(result.exitCode, isNot(0));
      expect(given().existsSync(), isFalse);
    });
  });
}

/// Where the stand-in flutter writes what it was given, beside itself.
const _given = r'$(dirname "$0")/given';
