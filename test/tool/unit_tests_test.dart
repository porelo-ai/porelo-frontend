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
      // A flutter that adds the arguments it was given, one a line, and a line `end` after each call, and ends as the
      // test asks: FLUTTER_EXIT, or for its n-th call FLUTTER_EXIT_<n>.
      standIn(
        'flutter',
        'printf "%s\\n" "\$@" end >> "$_given"\n'
            'n=\$(grep -c "^end\$" "$_given")\n'
            'code=\$(printenv "FLUTTER_EXIT_\$n" || echo "\${FLUTTER_EXIT:-0}")\n'
            'exit "\$code"',
      );
    });

    tearDown(() => scratch.deleteSync(recursive: true));

    Future<ProcessResult> run(List<String> arguments, {String exit = '0', Map<String, String> more = const {}}) =>
        Process.run(
          'bash',
          ['${scratch.path}/tool/unit_tests.sh', ...arguments],
          environment: {
            'PATH': '${scratch.path}/bin:${Platform.environment['PATH']}',
            'FLUTTER_EXIT': exit,
            'UNIT_TESTS_LINE_LIMIT': '',
            ...more,
          },
        );

    File given() => File('${scratch.path}/bin/given');

    /// The arguments of each call of flutter, in order.
    List<List<String>> calls() {
      final result = <List<String>>[[]];
      for (final line in given().readAsLinesSync()) {
        line == 'end' ? result.add([]) : result.last.add(line);
      }
      return result..removeLast();
    }

    test('gives flutter test the share\'s files with the filter and the report the build reads', () async {
      final result = await run(['1', '2']);
      expect(result.exitCode, 0, reason: '${result.stderr}');
      expect(calls().single, [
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
      expect(calls().single, [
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

    // On Windows flutter is flutter.bat, and cmd.exe refuses a command line over 8,191 characters before any test runs.
    // Each argument counts a space and two quotes besides its own length: test/a_test.dart 19, test/deep/d_test.dart 24,
    // and `test --no-pub --concurrency 1` 38.
    test('gives the files in calls whose arguments stay under the line limit, every file once, in order', () async {
      final result = await run(['0', '1', '--', '--concurrency', '1'], more: {'UNIT_TESTS_LINE_LIMIT': '95'});
      expect(result.exitCode, 0, reason: '${result.stderr}');
      const fixed = ['test', '--no-pub', '--concurrency', '1'];
      expect(calls(), [
        [...fixed, 'test/a_test.dart', 'test/b_test.dart', 'test/c_test.dart'],
        [...fixed, 'test/deep/d_test.dart'],
      ]);
      expect(result.stdout, contains('batch 2 of 2'));
    });

    test('runs every batch when one is red, and ends as the first red one ended', () async {
      final result = await run(
        ['0', '1', '--', '--concurrency', '1'],
        more: {'UNIT_TESTS_LINE_LIMIT': '70', 'FLUTTER_EXIT_2': '5', 'FLUTTER_EXIT_3': '7'},
      );
      expect(calls(), hasLength(4));
      expect(result.exitCode, 5);
    });

    test('gives one call when the files fit under the limit, and one call when no limit is set', () async {
      final fits = await run(['0', '1', '--', '--concurrency', '1'], more: {'UNIT_TESTS_LINE_LIMIT': '7000'});
      expect(fits.exitCode, 0, reason: '${fits.stderr}');
      expect(calls(), hasLength(1));
      given().deleteSync();
      final unbounded = await run(['0', '1', '--', '--concurrency', '1']);
      expect(unbounded.exitCode, 0, reason: '${unbounded.stderr}');
      expect(calls().single, hasLength(8));
    });

    test('splits on Windows alone, where uname names a Windows shell, when no limit is set', () async {
      // Enough files that their arguments pass 7,000 characters: 300 of 40 characters, 43 with a space and two quotes.
      for (var i = 0; i < 300; i++) {
        File('${scratch.path}/test/many/file_${'$i'.padLeft(3, '0')}_long_enough_test.dart')
            .createSync(recursive: true);
      }
      Future<int> callsUnder(String system) async {
        standIn('uname', 'echo $system');
        if (given().existsSync()) given().deleteSync();
        final result = await Process.run(
          'bash',
          ['${scratch.path}/tool/unit_tests.sh', '0', '1', '--', '--concurrency', '1'],
          environment: {'PATH': '${scratch.path}/bin:${Platform.environment['PATH']}'},
          includeParentEnvironment: false,
        );
        expect(result.exitCode, 0, reason: '$system: ${result.stderr}');
        expect(calls().expand((call) => call).where((a) => a.endsWith('_test.dart')), hasLength(304));
        return calls().length;
      }

      expect(await callsUnder('MINGW64_NT-10.0-26100'), 2);
      expect(await callsUnder('MSYS_NT-10.0-26100'), 2);
      expect(await callsUnder('Linux'), 1);
    });

    test(
      'runs nothing when batches would leave a file report holding the last one alone, or a file cannot fit',
      () async {
        for (final (arguments, limit) in [
          // The build's own filter and report take 103.
          (['0', '1'], '160'),
          (['0', '1', '--', '--concurrency', '1'], '40'),
          (['0', '1', '--', '--concurrency', '1'], 'many'),
        ]) {
          final result = await run(arguments, more: {'UNIT_TESTS_LINE_LIMIT': limit});
          expect(result.exitCode, 2, reason: 'refuses $arguments under $limit');
          expect(result.stderr, isNotEmpty, reason: 'says why for $arguments under $limit');
          expect(given().existsSync(), isFalse, reason: 'runs no flutter for $arguments under $limit');
        }
      },
    );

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
