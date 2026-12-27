@Tags(<String>['repo'])
@TestOn('linux') // The job runs on Linux, and its script needs that bash.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

/// What the Build puts beside the Mac's disk image.
void main() {
  final build = loadYaml(File('.github/workflows/build.yml').readAsStringSync()) as YamlMap;
  final jobs = build['jobs'] as YamlMap;
  final macos = jobs['macos'] as YamlMap;
  final macSteps = (macos['steps'] as YamlList).cast<YamlMap>();
  const publishOnly =
      "github.event_name == 'workflow_dispatch' && inputs.publish_only && github.ref == 'refs/heads/main'";

  // Harm: publishing alone leaves the Mac without a disk image, or rents two runners that only run tests.
  test('publishing alone builds only the Mac share that makes the image', () {
    expect(macos['if'], "vars.PORELO_PUBLISH == 'true'");
    expect((macos['env'] as YamlMap)['PUBLISH_ONLY'], '\${{ $publishOnly }}');
    final matrix = (macos['strategy'] as YamlMap)['matrix'] as YamlMap;
    expect(matrix['shard'], "\${{ fromJSON($publishOnly && '[0]' || '[0,1,2]') }}");
    for (final name in ['Build', 'Pack the disk image']) {
      expect(macSteps.singleWhere((step) => step['name'] == name)['if'], r'${{ matrix.shard == 0 }}');
    }
    final artifact = macSteps.singleWhere((step) => (step['with'] as YamlMap?)?['name'] == 'macos');
    expect(artifact['if'], r'${{ matrix.shard == 0 }}');
  });

  // Harm: publishing alone still pays for Mac analysis or tests, or loses the image's architecture and signature checks.
  test('the Mac skips analysis and every test but keeps the image checks when publishing alone', () {
    final checks = macSteps
        .where((step) => RegExp(r'\b(test|analyze)\b|unit_tests\.sh').hasMatch('${step['run']}'))
        .toList();
    expect(checks.map((step) => step['name']), ['Analyze', 'Test', 'Test porelo-host']);
    for (final step in checks) {
      expect(step['if'], contains("env.PUBLISH_ONLY != 'true'"), reason: '${step['name']}');
    }
    final logs = macSteps.singleWhere(
      (step) => '${(step['with'] as YamlMap?)?['name']}'.startsWith('macos-test-output-'),
    );
    expect(logs['if'], contains("env.PUBLISH_ONLY != 'true'"));
    final pack = macSteps.singleWhere((step) => step['name'] == 'Pack the disk image');
    expect(pack['run'], contains('lipo -archs'));
    expect(pack['run'], contains('tool/macos-package.sh'));
    expect(pack['if'], isNot(contains('PUBLISH_ONLY')));
  });

  // Harm: a failed Mac holds back Linux packages, or skipped Linux tests prevent publishing alone from being reached.
  test('Linux publication has no Mac dependency and tolerates its skipped tests when publishing alone', () {
    final publish = jobs['publish'] as YamlMap;
    final visited = <String>{};
    void visit(String name) {
      if (!visited.add(name)) return;
      final needs = (jobs[name] as YamlMap)['needs'];
      for (final dependency
          in needs is YamlList ? needs.cast<String>() : <String>[if (needs != null) needs as String]) {
        visit(dependency);
      }
    }

    visit('publish');
    expect(visited, contains('build'), reason: 'the dependency search must reach the Linux build');
    expect(visited.where((name) => name.contains('macos') || name == 'lima'), isEmpty);
    expect(publish['if'], contains('!cancelled()'));
    expect(
      '${publish['if']}'.replaceAll(RegExp(r'\s+'), ' '),
      contains("($publishOnly && needs.build.result == 'success')"),
    );
  });

  // Harm: an unattested image or an image with no published Linux version is offered, or skipped needs suppress it.
  test('the Mac image is attested and published after successful Linux publication even with skipped ancestors', () {
    final attest = jobs['attest-macos'] as YamlMap;
    expect(attest['needs'], ['macos']);
    expect(attest['if'], contains('!cancelled()'));
    expect(attest['if'], contains("needs.macos.result == 'success'"));
    expect(attest['if'], isNot(contains('publish_only')));
    final publish = jobs['publish-macos'] as YamlMap;
    expect(publish['needs'], ['build', 'macos', 'attest-macos', 'publish']);
    expect(publish['if'], contains('!cancelled()'));
    for (final job in ['build', 'macos', 'attest-macos', 'publish']) {
      expect(publish['if'], contains("needs.$job.result == 'success'"));
    }
    expect(publish['if'], isNot(contains('publish_only')));
  });

  // Harm: the image has a different snapshot version than the Linux packages published in the same run.
  test('the Mac image keeps the Linux run number and channel', () {
    final stamp = macSteps.singleWhere((step) => step['name'] == 'Build')['run'] as String;
    expect(stamp, contains(r'version="$version~snapshot.$GITHUB_RUN_NUMBER"'));
    expect(stamp, contains(r'--dart-define=PORELO_VERSION=$version'));
    expect(((jobs['publish-macos'] as YamlMap)['env'] as YamlMap)['CHANNEL'], r'${{ needs.build.outputs.channel }}');
  });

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
