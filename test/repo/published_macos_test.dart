@Tags(<String>['repo'])
@TestOn('linux') // The job runs on Linux, and its script needs that bash.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

/// What the Build puts beside the Mac's disk image.
void main() {
  late Directory work;

  setUp(() => work = Directory.systemTemp.createTempSync('published-macos'));
  tearDown(() => work.deleteSync(recursive: true));

  Future<ProcessResult> bash(String script, {Map<String, String> environment = const <String, String>{}}) =>
      Process.run('bash', <String>['-e', '-c', script], workingDirectory: work.path, environment: environment);

  // Harm: the tests' output of the Build, or the app's own source folder, is published beside the disk image, for
  // everybody to read, and the job then fails on it.
  for (final channel in const <String>['snapshots', 'releases']) {
    test('the disk image, its checksum and its attestation alone are published to $channel', () async {
      final build = loadYaml(File('.github/workflows/build.yml').readAsStringSync()) as YamlMap;
      final steps = (((build['jobs'] as YamlMap)['publish-macos'] as YamlMap)['steps'] as YamlList).cast<YamlMap>();
      final fetched = [
        for (final step in steps)
          if ('${step['uses']}'.startsWith('actions/download-artifact@')) step['with'] as YamlMap,
      ];
      expect([for (final each in fetched) each['name']], ['macos', 'macos-attestation']);

      // The job's folder: the checkout with everything the repository has at its root, then the artifacts.
      final tracked = await Process.run('git', const <String>['ls-tree', '-d', '-r', '--name-only', 'HEAD']);
      expect(tracked.exitCode, 0, reason: '${tracked.stderr}');
      for (final folder in '${tracked.stdout}'.split('\n').where((each) => each.isNotEmpty)) {
        Directory('${work.path}/$folder').createSync(recursive: true);
      }
      const image = 'porelo-frontend-1.2.3-macos-arm64.dmg';
      const attestation = 'porelo-frontend-1.2.3-macos-arm64.sigstore.json';
      // Where an artifact lands: a path of its own, or one in the job's folder.
      String placeOf(YamlMap artifact) {
        final path = '${artifact['path']}'.replaceFirst(r'${{ runner.temp }}', '${work.path}/temp');
        return path.startsWith('/') ? path : '${work.path}/$path';
      }

      void puts(YamlMap artifact, String file) {
        final folder = Directory(placeOf(artifact))..createSync(recursive: true);
        File('${folder.path}/$file').writeAsStringSync(file);
      }

      puts(fetched.first, image);
      puts(fetched.last, attestation);
      final sums = await bash('cd "${placeOf(fetched.first)}" && sha256sum $image > SHA256SUMS');
      expect(sums.exitCode, 0, reason: '${sums.stderr}');

      // A stand-in for the store: a folder of files, as the real one takes them.
      File('${work.path}/tool/artifactory.sh').writeAsStringSync(r'''
art_put() { mkdir -p "store/$(dirname "$2")"; printf '%s\n' "$2" >> put; [ ! -f "$1" ] || cp "$1" "store/$2"; }
art_get() { art_code=404; [ ! -f "store/$1" ] || { cp "store/$1" "$2"; art_code=200; }; }
''');
      // A stand-in for the program that says which files a release still lacks: all of them.
      File('${work.path}/build/jdk-cp.txt').createSync(recursive: true);
      final java = File('${work.path}/programs/java')..createSync(recursive: true);
      java.writeAsStringSync('#!/bin/bash\nshift 5\nwhile [ \$# -gt 0 ]; do echo "\$1"; shift 2; done\n');
      expect((await bash('chmod +x programs/java')).exitCode, 0);
      final upload = steps.singleWhere((step) => step['name'] == 'Upload the disk image');
      final ran = await bash(
        upload['run'] as String,
        environment: <String, String>{
          'CHANNEL': channel,
          'JF_URL': 'https://store.example.org',
          'JF_ACCESS_TOKEN': 'not-a-token',
          'RUNNER_TEMP': '${work.path}/temp',
          'PATH': '${work.path}/programs:${Platform.environment['PATH']}',
        },
      );

      final folder = 'porelo-dist-macos/$channel/1.2.3';
      expect(
        File('${work.path}/put').readAsLinesSync(),
        unorderedEquals(<String>['$folder/SHA256SUMS', '$folder/$image', '$folder/$attestation']),
        reason: '${ran.stdout}${ran.stderr}',
      );
      expect(ran.exitCode, 0, reason: '${ran.stdout}${ran.stderr}');
    });
  }

  // Harm: a folder given by mistake is published as an empty file of its name.
  test('nothing but a file is uploaded', () async {
    final here = Directory.current.path;
    Directory('${work.path}/folder').createSync();
    final ran = await bash(
      '. "\$HERE/tool/artifactory.sh"; art_call() { touch called; art_code=201; }; art_put folder some/place',
      environment: <String, String>{
        'HERE': here,
        'JF_ACCESS_TOKEN': 'not-a-token',
        'ART_BASE': 'https://store.example.org',
      },
    );
    expect(ran.exitCode, isNot(0));
    expect('${ran.stderr}', contains('folder is no file'));
    expect(File('${work.path}/called').existsSync(), isFalse);
  });
}
