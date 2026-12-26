// A check of the repository's own tests, not of the app: see dart_test.yaml.
@Tags(<String>['repo'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Every test file that opens a unix socket carries the mark `linux`, which the Windows workflow leaves out, or runs
/// everywhere but on Windows: Windows goes down when a program ends with such a socket still open at the other end.
void main() {
  final opens = RegExp(r'MockDaemon\(|InternetAddressType\.unix|other_sockets\.dart|planner_proxy\.dart');
  final marked = RegExp(r"(?:@Tags\([^)]*|tags: )'(?:linux|live)'|(?:@TestOn\(|testOn: )'!windows'");

  /// The test files under [folder] that open one and carry no mark, and how many open one.
  (List<String>, int) unmarked(String folder) {
    final open = [
      for (final file in Directory(folder).listSync(recursive: true).whereType<File>())
        if (file.path.endsWith('_test.dart') && opens.hasMatch(file.readAsStringSync())) file,
    ];
    return (
      [
        for (final file in open)
          if (!marked.hasMatch(file.readAsStringSync())) file.path,
      ],
      open.length,
    );
  }

  test('a test that opens a unix socket is kept from Windows', () {
    final (missing, found) = unmarked('test');
    expect(found, greaterThan(40), reason: 'the search finds those that do');
    expect(missing.where((each) => !each.endsWith('unix_sockets_marked_test.dart')), isEmpty);
    expect(unmarked('packages/porelo_host/test').$1, isEmpty);
  });
}
