import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The integration steps are compiled with the window, but run only where there is a real machine.
void main() {
  // Harm: a figure of a machine's page gets another name, and a step waits for the old one until its time is over.
  test('a step against a real machine asks for a figure the page can have', () {
    final figure = RegExp(r"'machine-figure (\w+)'");
    final page = File('lib/src/app/machine_page.dart').readAsStringSync();
    final there = {for (final shown in RegExp(r'section: MachineSection\.(\w+)').allMatches(page)) shown[1]!};
    expect(there, isNotEmpty);
    final asked = <String>{};
    final stale = <String>[];
    for (final file in Directory('integration_test').listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart')) continue;
      for (final named in figure.allMatches(file.readAsStringSync())) {
        asked.add(named[1]!);
        if (!there.contains(named[1])) stale.add('${file.path}: ${named[1]}');
      }
    }
    expect(asked, containsAll(<String>['tasks', 'credentials']));
    expect(stale, isEmpty);
  });
}
