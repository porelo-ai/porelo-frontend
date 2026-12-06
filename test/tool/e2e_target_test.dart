// Linux only: it runs tool/e2e.sh in Bash.
@Tags(<String>['linux', 'tool'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Holds tool/e2e.sh to its own target unless one is named, whatever options with values come before it.
void main() {
  late Directory tree;

  setUp(() {
    tree = Directory.systemTemp.createTempSync('e2e-target-');
    final tool = Directory('${tree.path}/tool')..createSync();
    File('tool/e2e.sh').copySync('${tool.path}/e2e.sh');
    File('${tool.path}/fetch_pinned_git.sh').writeAsStringSync('true\n');
    File('${tree.path}/.dart_tool/package_config.json')
      ..createSync(recursive: true)
      ..writeAsStringSync('got\n');
    final bin = Directory('${tree.path}/bin')..createSync();
    // A stand-in that writes what flutter test would have been given, one word a line.
    File('${bin.path}/xvfb-run').writeAsStringSync('#!/bin/sh\nprintf "%s\\n" "\$@" > "${tree.path}/given"\n');
    Process.runSync('chmod', <String>['755', '${bin.path}/xvfb-run']);
  });

  tearDown(() => tree.deleteSync(recursive: true));

  /// The words flutter test got after `-d linux`.
  Future<List<String>> given(List<String> arguments) async {
    final script = await Process.run(
      'bash',
      <String>['tool/e2e.sh', ...arguments],
      workingDirectory: tree.path,
      environment: <String, String>{
        'PATH': '${tree.path}/bin:${Platform.environment['PATH']}',
        'HOME': tree.path,
        'PORELO_E2E_HOST': 'nobody@e2e.invalid',
        'PORELO_E2E_REMOTE_SOCKET': '/run/user/0/porelo/porelod.sock',
      },
      includeParentEnvironment: false,
    );
    expect(script.exitCode, 0, reason: '${script.stdout}${script.stderr}');
    final words = File('${tree.path}/given').readAsLinesSync();
    return words.sublist(words.indexOf('linux') + 1);
  }

  const own = 'integration_test/reaching_a_machine_test.dart';
  const other = 'integration_test/other_test.dart';

  // Harm: an option's value is taken for a target, and flutter test runs all of test/ on a desktop.
  test("an option's value is never a target", () async {
    expect(await given(['-r', 'expanded']), ['-r', 'expanded', own]);
    expect(await given(['--reporter', 'expanded', '--timeout', '5m']), [
      '--reporter',
      'expanded',
      '--timeout',
      '5m',
      own,
    ]);
    expect(await given(['--plain-name', 'reaches', '-t', 'linux']), ['--plain-name', 'reaches', '-t', 'linux', own]);
  });

  test("the Build's call keeps the script's own target", () async {
    expect(await given(['--file-reporter=json:build/e2e-results.json']), [
      '--file-reporter=json:build/e2e-results.json',
      own,
    ]);
  });

  test('a named target replaces it, after options with values too', () async {
    expect(await given([other]), [other]);
    expect(await given(['-r', 'expanded', other]), ['-r', 'expanded', other]);
    expect(await given(['--machine', other]), ['--machine', other], reason: 'a flag without a value takes no word');
  });
}
