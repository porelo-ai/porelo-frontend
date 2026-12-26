@Tags(<String>['tool'])
@TestOn('mac-os')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The script that packs the app for a Mac, with an app of one small program made here.
void main() {
  late Directory scratch;
  late String app;

  Future<void> run(String program, List<String> arguments) async {
    final done = await Process.run(program, arguments);
    expect(done.exitCode, 0, reason: '$program ${arguments.join(' ')}: ${done.stderr}');
  }

  Future<ProcessResult> pack({Map<String, String> environment = const {}}) => Process.run(
    'bash',
    ['tool/macos-package.sh', app, '${scratch.path}/parts', '${scratch.path}/out'],
    environment: {'PORELO_WINDOW_VERSION': '0.1.0', ...environment},
  );

  setUp(() async {
    scratch = await Directory.systemTemp.createTemp('macos-package-');
    addTearDown(() => scratch.delete(recursive: true));
    app = '${scratch.path}/trial.app';
    await Directory('$app/Contents/MacOS').create(recursive: true);
    await Directory('${scratch.path}/parts').create();
    await File('${scratch.path}/main.c').writeAsString('int main(void) { return 0; }\n');
    await run('clang', ['-o', '$app/Contents/MacOS/trial', '${scratch.path}/main.c']);
    await File('$app/Contents/Info.plist').writeAsString(
      '<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict>'
      '<key>CFBundleExecutable</key><string>trial</string>'
      '<key>CFBundleIdentifier</key><string>ai.porelo.trial</string>'
      '<key>CFBundlePackageType</key><string>APPL</string></dict></plist>',
    );
  });

  // Harm: macOS refuses to start an app without a signature on a Mac with Apple silicon, after a person downloaded it.
  test('refuses an app whose signature does not verify, and packs nothing', () async {
    await run('codesign', ['--remove-signature', '$app/Contents/MacOS/trial']);
    final said = await pack();
    expect(said.exitCode, 65);
    expect('${said.stderr}', contains('does not verify'));
    expect(Directory('$app/Contents/Helpers').existsSync(), isFalse);
    expect(Directory('${scratch.path}/out').existsSync(), isFalse);
  });

  // Harm: the app carries a collection, a command or adapters nobody named, or none, and is published so.
  test('refuses a part that is missing, not released, changed or empty, and packs nothing', () async {
    await run('codesign', ['--force', '--sign', '-', app]);
    final parts = '${scratch.path}/parts';
    Future<String> archive(String name, Map<String, String> files) async {
      final from = Directory('${scratch.path}/$name')..createSync();
      for (final MapEntry(key: path, value: text) in files.entries) {
        path.endsWith('/')
            ? Directory('${from.path}/$path').createSync(recursive: true)
            : (File('${from.path}/$path')..createSync(recursive: true)).writeAsStringSync(text);
      }
      await run('tar', ['-czf', '$parts/$name.tar.gz', '-C', from.path, '.']);
      return '${(await Process.run('shasum', ['-a', '256', '$parts/$name.tar.gz'])).stdout}'.split(' ').first;
    }

    Map<String, String> named(String variable, String name, String sha256, {String version = '0.5.2'}) => {
      '${variable}_VERSION': version,
      '${variable}_SHA256': sha256,
      '${variable}_FILE': '$name.tar.gz',
    };
    final host = await archive('host', {'playbook.yml': ''});
    final client = await archive('client', {'porelo-client': ''});
    final adapters = await archive('adapters', {'adapters/README': '', 'porelo-client': 'another'});
    final hollow = await archive('hollow', {'porelo-client': '', 'licenses/': ''});
    final licensed = await archive('licensed', {'porelo-client': '', 'licenses/LICENSE': 'text'});
    final forge = await archive('forge', {'adapters/forge/adapter': '', 'licenses/porelo-adapters/': ''});
    final other = List.filled(64, '0').join();
    final hostPart = named('PORELO_HOST_COLLECTION', 'host', host);
    final clientPart = named('PORELO_CLIENT', 'client', client);
    for (final (environment, said) in [
      (<String, String>{}, 'all three'),
      (named('PORELO_HOST_COLLECTION', 'host', other), 'porelo-host collection SHA-256: expected'),
      ({...named('PORELO_HOST_COLLECTION', 'host', host, version: '0.5.2-snapshot.4'), 'PORELO_RELEASED': '1'}, 'only'),
      ({...hostPart, ...named('PORELO_CLIENT', 'client', other)}, 'porelo-client SHA-256: expected'),
      ({...hostPart, ...clientPart, ...named('PORELO_ADAPTERS', 'adapters', other)}, 'porelo-adapters SHA-256'),
      ({...hostPart, ...clientPart, ...named('PORELO_ADAPTERS', 'adapters', adapters)}, 'no forge adapter'),
      for (final (name, sha256) in [('client', client), ('hollow', hollow)])
        (
          {...hostPart, ...named('PORELO_CLIENT', name, sha256), ...named('PORELO_ADAPTERS', 'forge', forge)},
          'porelo-client comes without its licenses',
        ),
      (
        {...hostPart, ...named('PORELO_CLIENT', 'licensed', licensed), ...named('PORELO_ADAPTERS', 'forge', forge)},
        'porelo-adapters comes without its licenses',
      ),
    ]) {
      final refused = await pack(environment: environment);
      expect(refused.exitCode, 65, reason: said);
      expect('${refused.stderr}', contains(said));
      expect(Directory('$app/Contents/Helpers').existsSync(), isFalse, reason: said);
      expect(Directory('${scratch.path}/out').existsSync(), isFalse, reason: said);
    }
  });
}
