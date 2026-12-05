@Tags(<String>['repo'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Holds the interface's widgets to drawing and asking: a file, a process or the system is reached through `app/`.
///
/// A widget that reads a file or starts a program can only be tested with that file or program there, and its
/// failures are caught in a widget where nothing else can see or reuse them.
void main() {
  final widgets = Directory('lib/src/ui')
      .listSync(recursive: true)
      .whereType<File>()
      .where((file) => file.path.endsWith('.dart'))
      .toList();

  test('the interface directory was found at all', () {
    // Without this the test below passes by examining nothing.
    expect(widgets, isNotEmpty);
  });

  test('no widget file imports dart:io', () {
    final importing = <String>[
      for (final file in widgets)
        if (RegExp(r'''^\s*(import|export)\s+['"]dart:io['"]''', multiLine: true).hasMatch(file.readAsStringSync()))
          file.path,
    ];
    expect(importing, isEmpty, reason: 'these reach files, processes or the system themselves; app/ does that');
  });
}
