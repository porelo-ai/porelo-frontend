// Linux only: it runs tool/e2e.sh in Bash.
@Tags(<String>['linux', 'tool'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Holds tool/e2e.sh to getting a tree's dependencies where nobody got them yet, and to leaving them as they are where
/// the build's own step got them.
void main() {
  late Directory tree;

  setUp(() {
    tree = Directory.systemTemp.createTempSync('e2e-dependencies-');
    final tool = Directory('${tree.path}/tool')..createSync();
    File('tool/e2e.sh').copySync('${tool.path}/e2e.sh');
    // Stand-ins that say they ran; the one for pub writes the package configuration as pub does.
    File('${tool.path}/pub_get.sh').writeAsStringSync(
      'echo pub_get >> "${tree.path}/ran"\n'
      'mkdir -p .dart_tool && echo got > .dart_tool/package_config.json\n',
    );
    File('${tool.path}/fetch_pinned_git.sh').writeAsStringSync('echo fetch_pinned_git >> "${tree.path}/ran"\n');
    final bin = Directory('${tree.path}/bin')..createSync();
    File('${bin.path}/xvfb-run').writeAsStringSync('#!/bin/sh\nexit 0\n');
    Process.runSync('chmod', <String>['755', '${bin.path}/xvfb-run']);
  });

  tearDown(() => tree.deleteSync(recursive: true));

  Future<(int, List<String>)> run() async {
    final script = await Process.run(
      'bash',
      <String>['tool/e2e.sh'],
      workingDirectory: tree.path,
      environment: <String, String>{
        'PATH': '${tree.path}/bin:${Platform.environment['PATH']}',
        'HOME': tree.path,
        'PORELO_E2E_HOST': 'nobody@e2e.invalid',
        'PORELO_E2E_REMOTE_SOCKET': '/run/user/0/porelo/porelod.sock',
      },
      includeParentEnvironment: false,
    );
    final ran = File('${tree.path}/ran');
    return (script.exitCode, ran.existsSync() ? ran.readAsLinesSync() : <String>[]);
  }

  // Harm: a fresh clone or a copied tree ends red before its test, since nothing got its dependencies.
  test('a tree whose dependencies were never got gets them before its test', () async {
    final (code, ran) = await run();
    expect(code, 0);
    expect(ran.first, 'pub_get');
    expect(File('${tree.path}/.dart_tool/package_config.json').readAsStringSync().trim(), 'got');
  });

  // Harm: the build's own package configuration is written again with whatever cache this caller has.
  test("a tree whose dependencies were got keeps its package configuration", () async {
    File('${tree.path}/.dart_tool/package_config.json')
      ..createSync(recursive: true)
      ..writeAsStringSync('the build got these\n');
    final (code, ran) = await run();
    expect(code, 0);
    expect(ran, isNot(contains('pub_get')));
    expect(File('${tree.path}/.dart_tool/package_config.json').readAsStringSync(), 'the build got these\n');
  });
}
