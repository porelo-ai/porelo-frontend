@Tags(<String>['repo'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The patched third-party copy: analysis_options.yaml excludes it and PATCHED.md says what differs, so the Build
/// leaves it alone.
const _thirdParty = 'packages/xterm';

void main() {
  final packages = [
    for (final entry in Directory('packages').listSync())
      if (File('${entry.path}/pubspec.yaml').existsSync() && entry.path != _thirdParty) entry.path,
  ]..sort();
  final script = File('tool/pub_get.sh').readAsStringSync();
  final windows = File('.github/workflows/windows.yml').readAsStringSync();
  // The plain Build's executions alone: a profile's run only where that profile is chosen, and a comment runs nothing.
  final whole = File('pom.xml').readAsStringSync().replaceAll(RegExp(r'<!--.*?-->', dotAll: true), '');
  final profiles = whole.indexOf('<profiles>');
  final pom = profiles < 0 ? whole : whole.substring(0, profiles);

  /// The text of the `<execution>` with [id] in pom.xml.
  String execution(String id) {
    final start = pom.indexOf('<id>$id</id>');
    expect(start, isNonNegative, reason: 'pom.xml has no execution $id');
    return pom.substring(start, pom.indexOf('</execution>', start));
  }

  test('the project has packages of its own', () {
    expect(packages, isNotEmpty);
  });

  for (final package in packages) {
    test('$package gets its dependencies in tool/pub_get.sh', () {
      expect(
        script,
        matches(RegExp('^get .*--directory=${RegExp.escape(package)}(\\s|\$)', multiLine: true)),
        reason: '$package is not got by tool/pub_get.sh',
      );
      // The Windows workflow gets its dependencies in a list of its own.
      expect(
        windows,
        matches(RegExp('pub get --directory=${RegExp.escape(package)}(\\s|\$)', multiLine: true)),
        reason: '$package is not got by .github/workflows/windows.yml',
      );
    });

    test('$package is formatted by the Build', () {
      expect(
        execution('dart-format'),
        contains('<argument>$package</argument>'),
        reason: '$package is not among the dart-format arguments of pom.xml',
      );
    });

    // A package without a test folder has nothing to run; one that gains tests must be run, whole: in its own folder or
    // named as a whole, and skipped only where the Build skips its tests.
    test('$package is tested by the Build', skip: Directory('$package/test').existsSync() ? false : 'has no tests', () {
      final tests = RegExp(
        r'<execution>.*?</execution>',
        dotAll: true,
      ).allMatches(pom).map((match) => match.group(0)!).where((text) => text.contains('<phase>test</phase>'));
      expect(
        tests.any(
          (text) =>
              RegExp(r'<skip>\$\{(skipTests|skipUnitTests)\}</skip>').hasMatch(text) &&
              (text.contains('<workingDirectory>$package</workingDirectory>') ||
                  text.contains('<argument>$package</argument>')),
        ),
        isTrue,
        reason: '$package has no test execution of the plain Build in pom.xml',
      );
    });
  }
}
