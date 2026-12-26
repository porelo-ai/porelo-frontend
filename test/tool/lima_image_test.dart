@Tags(<String>['linux', 'tool'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

/// `tool/lima_image.sh`, with a stand-in for `curl` and a home of its own.
///
/// Linux only: the job that calls it runs on macOS, and its Bash is held to what both have.
void main() {
  const url = 'https://images.example.org/ubuntu-server-cloudimg-amd64.img';
  final image = utf8.encode('the image');
  late Directory home;
  late File kept;

  setUp(() {
    home = Directory.systemTemp.createTempSync('lima-image-');
    kept = File('${home.path}/Library/Caches/lima/download/by-url-sha256/${sha256.convert(utf8.encode(url))}/data')
      ..createSync(recursive: true)
      ..writeAsBytesSync(image);
  });
  tearDown(() => home.deleteSync(recursive: true));

  Future<ProcessResult> run(String what, {String definition = '', String answers = '200'}) async {
    final file = File('${home.path}/definition.dart')
      ..writeAsStringSync(
        definition.isNotEmpty
            ? definition
            : "const a =\n    '${url.replaceFirst('amd64', 'arm64')}';\nconst b = 'sha256:${'7' * 64}';\n"
                  "const c =\n    '$url';\nconst d = 'sha256:${sha256.convert(image)}';\n",
      );
    File('${home.path}/curl').writeAsStringSync('#!/bin/bash\nprintf %s $answers\n');
    await Process.run('chmod', ['755', '${home.path}/curl']);
    return Process.run(
      'bash',
      ['tool/lima_image.sh', what, file.path],
      environment: {'HOME': home.path, 'PATH': '${home.path}:${Platform.environment['PATH']}'},
    );
  }

  // Harm: the job keeps another folder than Lima reads, or the image of the other processor, and fetches 846 MB each time.
  test('it names the image for Intel, its digest and the folder Lima keeps it in', () async {
    final result = await run('named');
    expect(result.stdout, 'url=$url\nsha256=${sha256.convert(image)}\nfolder=${kept.parent.path}\n');
    expect(
      (await run('named', definition: "'${url.replaceFirst('amd64', 'arm64')}' 'sha256:${'7' * 64}'")).exitCode,
      1,
    );
  });

  // Harm: a kept copy that was changed becomes the VM, since Lima compares only the digest it wrote beside it.
  test('a kept copy that is not the image is taken away, and one that is stays', () async {
    expect((await run('check')).exitCode, 0);
    expect(kept.existsSync(), isTrue);
    kept.writeAsStringSync('x', mode: FileMode.append);
    expect((await run('check')).exitCode, 0);
    expect(kept.existsSync(), isFalse);
  });

  // Harm: the kept image hides that its address is gone, or an outage of the server turns the Build red.
  test('an address that is gone is red, and one that does not answer is only said', () async {
    for (final gone in ['404', '410']) {
      expect((await run('check', answers: gone)).exitCode, 1, reason: gone);
    }
    for (final silent in ['000', '503']) {
      final result = await run('check', answers: silent);
      expect(result.exitCode, 0, reason: silent);
      expect(result.stdout, contains('::notice::'), reason: silent);
    }
  });
}
