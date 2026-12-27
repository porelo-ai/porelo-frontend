import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

/// When the test against a Lima VM runs: `.github/workflows/lima.yml`, apart from the Build.
void main() {
  YamlMap workflow(String name) => loadYaml(File('.github/workflows/$name').readAsStringSync()) as YamlMap;

  // Harm: a slow or silent runner turns a push or a pull request red, or a release goes out without the test.
  test('it runs by night, by hand and for a release tag alone', () {
    final on = workflow('lima.yml')['on'] as YamlMap;
    expect(on.keys, unorderedEquals(<String>['schedule', 'workflow_dispatch', 'push']));
    expect(on['push'], {
      'tags': ['v*'],
    });
    expect((on['schedule'] as YamlList).single, contains('cron'));
  });

  // Harm: the test runs in the Build as well, and the push it was taken out for is red again.
  test('the Build does not run it', () {
    final jobs = workflow('build.yml')['jobs'] as YamlMap;
    expect(jobs.values.map((job) => '$job'), everyElement(isNot(contains('a_lima_vm_test.dart'))));
    expect('${(workflow('lima.yml')['jobs'] as YamlMap)['lima']}', contains('a_lima_vm_test.dart'));
  });
}
