@Tags(<String>['tool'])
@TestOn('mac-os || linux')
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The scripts that take what the app carries, run with this system's own tools: the disk image is packed on macOS, whose
/// tools take their options otherwise than those of Linux.
void main() {
  const digest = '039058c6f2c0cb492c533b0a4d14ef77cc0f78abccced5287d84a1a2011cfb81';
  const commit = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
  late Directory scratch;

  setUp(() async {
    scratch = await Directory.systemTemp.createTemp('carried-parts-');
    addTearDown(() => scratch.delete(recursive: true));
  });

  Future<void> taken(String script, List<String> arguments, String file, Map<String, String> environment) async {
    await File('${scratch.path}/$file').writeAsBytes(const [1, 2, 3]);
    final said = await Process.run('bash', [script, ...arguments], environment: environment);
    expect(said.exitCode, 0, reason: '${said.stderr}');
    final part = File('${scratch.path}/out/$file');
    expect(part.readAsBytesSync(), const [1, 2, 3]);
    expect(part.statSync().modeString(), 'rw-r--r--');
  }

  // Harm: the Build stops before the disk image is packed, and no Mac gets a new version.
  for (final (product, version, folder) in const [
    ('porelo-client', '0.5.2-snapshot.7', 'porelo-client/0.5.2-snapshot.7/'),
    ('porelo-adapters', '0.5.1~snapshot.7', ''),
  ]) {
    test('the archive of $product is taken, readable by all', () async {
      final file = '$product-$version-macos-arm64.tar.gz';
      await File('${scratch.path}/$product-latest.json')
          .writeAsString(jsonEncode({'version': version, 'file': '$folder$file', 'sha256': digest, 'commit': commit}));
      await taken(
        'tool/client_parts.sh',
        [product, 'macos-arm64', 'snapshots', '${scratch.path}/out'],
        file,
        {'PORELO_PARTS_SOURCE': scratch.path},
      );
    });
  }

  test('the collection of porelo-host is taken, readable by all', () async {
    const file = 'porelo-host-0.5.14.tar.gz';
    await File('${scratch.path}/SHA256SUMS').writeAsString('$digest  $file\n');
    await taken(
      'tool/fetch_collection.sh',
      ['0.5.14', digest, '${scratch.path}/out', file],
      file,
      {'PORELO_COLLECTION_SOURCE': scratch.path},
    );
  });
}
