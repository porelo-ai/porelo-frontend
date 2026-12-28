import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

/// When the test against a Lima VM runs: `.github/workflows/lima.yml`, apart from the Build.
void main() {
  YamlMap workflow(String name) => loadYaml(File('.github/workflows/$name').readAsStringSync()) as YamlMap;

  // Harm: a slow or lost runner turns a night, a push or a release red with nothing wrong in the window.
  test('it runs only when started by hand', () {
    expect((workflow('lima.yml')['on'] as YamlMap).keys, ['workflow_dispatch']);
  });

  // Harm: the test runs in the Build as well, and the push it was taken out for is red again.
  test('the Build does not run it', () {
    final jobs = workflow('build.yml')['jobs'] as YamlMap;
    expect(jobs.values.map((job) => '$job'), everyElement(isNot(contains('a_lima_vm_test.dart'))));
    expect('${(workflow('lima.yml')['jobs'] as YamlMap)['lima']}', contains('a_lima_vm_test.dart'));
  });
}
