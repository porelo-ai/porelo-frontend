import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The lines of [text] that name the planner or the package of its building block.
List<String> naming(String text) => [
  for (final line in text.split('\n'))
    if (line.contains('porelo_planning') || line.toLowerCase().contains('planner')) line.trim(),
];

void main() {
  // Harm: the window is bound to one of its building blocks again, so neither changes without the other.
  test('no code of the window but its list of blocks names the planner', () {
    final found = <String>[];
    var read = 0;
    for (final file in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart')) continue;
      final lines = naming(file.readAsStringSync());
      read++;
      if (file.path.replaceAll(r'\', '/') == 'lib/src/blocks.dart') {
        expect(lines, isNotEmpty, reason: 'the list of blocks is where the search must find a known line');
        continue;
      }
      found.addAll([for (final line in lines) '${file.path}: $line']);
    }
    expect(read, greaterThan(100), reason: 'the search went through the code');
    expect(found, isEmpty);
  });

  test('a planted import and a planted name are found', () {
    expect(naming("import 'package:porelo_planning/porelo_planning.dart';\nint a = 1;"), hasLength(1));
    expect(naming('final it = LocalPlanner();\nfinal other = 1;'), ['final it = LocalPlanner();']);
  });
}
