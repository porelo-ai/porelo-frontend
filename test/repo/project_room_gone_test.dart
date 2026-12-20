@Tags(<String>['repo'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Harm: a screen or a page still names a room no project has, and a person looks for it.
void main() {
  // Spaces and the two apostrophes alike, since a sentence wraps where it ends a line.
  final gone = RegExp(r"SetUpMessages|ProjectMessages|project(?:'|’)s(?:\s|\*|///?)+room", caseSensitive: false);

  Iterable<File> sources(String root, String ending) =>
      Directory(root).listSync(recursive: true).whereType<File>().where((file) => file.path.endsWith(ending));

  test('what is looked for is found where it stands', () {
    for (final text in ['ProjectMessages?', "'SetUpMessages'", "the project's\n/// room", 'The project’s room']) {
      expect(gone.hasMatch(text), isTrue, reason: text);
    }
    expect(gone.hasMatch("the project's rooms"), isTrue);
    expect(gone.hasMatch("a machine's room"), isFalse);
  });

  test("nothing names a project's room, or a call that set one up", () {
    final files = [...sources('lib', '.dart'), ...sources('doc', '.md')];
    expect(files.length, greaterThan(100), reason: 'the sources were not found');
    expect([
      for (final file in files)
        for (final hit in gone.allMatches(file.readAsStringSync())) '${file.path}: ${hit[0]}',
    ], isEmpty);
  });
}
