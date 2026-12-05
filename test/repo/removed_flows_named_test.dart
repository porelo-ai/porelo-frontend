@Tags(<String>['repo'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../support/removed_flows.dart';

void main() {
  // Harm: a sentence tells a person to use a flow nothing offers any more. The widget test reaches only the finder
  // and the project menu, so every text of the interface is read here.
  test('no text in the interface names a removed flow', () {
    final sources = Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'));
    expect(sources, isNotEmpty, reason: 'the interface directory was found at all');
    for (final source in sources) {
      final text = source.readAsStringSync();
      for (final words in removedFlows) {
        expect(text, isNot(contains(words)), reason: '${source.path} names $words');
      }
    }
  });
}
