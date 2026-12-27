@Tags(<String>['repo'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

/// What the Build puts beside the Mac's disk image.
void main() {
  // Harm: the tests' output of the Build is published beside the disk image, for everybody to read.
  test('the folder published for macOS holds the disk image and its attestation alone', () {
    final build = loadYaml(File('.github/workflows/build.yml').readAsStringSync()) as YamlMap;
    final steps = ((build['jobs'] as YamlMap)['publish-macos'] as YamlMap)['steps'] as YamlList;
    final fetched = [
      for (final step in steps.cast<YamlMap>())
        if ('${step['uses']}'.startsWith('actions/download-artifact@')) step['with'] as YamlMap,
    ];
    expect([for (final each in fetched) each['name']], ['macos', 'macos-attestation']);
  });
}
