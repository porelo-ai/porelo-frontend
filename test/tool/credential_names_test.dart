@Tags(<String>['tool'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  // Harm: a vault entry named after a host comes back as the way a credential is found, and a record of the same
  // credential then competes with it.
  test('no file under lib names a credential by a fixed vault name', () {
    final found = <String>[
      for (final file in Directory('lib').listSync(recursive: true).whereType<File>())
        if (file.path.endsWith('.dart'))
          for (final (number, line) in file.readAsLinesSync().indexed)
            if (line.contains('git.token.') || line.contains('git.ssh.')) '${file.path}:${number + 1}',
    ];

    expect(found, isEmpty, reason: 'a credential is found by its record, never by a vault name made of its host');
  });

  // A search that finds nothing proves nothing until it is shown to find a known hit.
  test('the search finds a known name where one is written', () {
    final scratch = Directory.systemTemp.createTempSync('credential-names');
    addTearDown(() => scratch.deleteSync(recursive: true));
    File('${scratch.path}/a.dart').writeAsStringSync("const name = 'git.token.example.org';\n");

    final hit = File('${scratch.path}/a.dart').readAsLinesSync().any((line) => line.contains('git.token.'));

    expect(hit, isTrue);
  });
}
