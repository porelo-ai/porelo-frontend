@Tags(<String>['tool'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  // Harm: the Build, or a task's image, compiles and tests with another Flutter than the one the repository pins.
  test('the Flutter SDK every Linux build takes is the version pubspec.yaml pins', () {
    final version = RegExp(
      r'^ *flutter: *(\d+\.\d+\.\d+) *$',
      multiLine: true,
    ).allMatches(File('pubspec.yaml').readAsStringSync()).single.group(1)!;
    final pin = RegExp(r'^(https://\S+/flutter_linux_(\d+\.\d+\.\d+)-stable\.tar\.xz) ([0-9a-f]{64})\n$')
        .firstMatch(File('tool/pins/flutter-linux').readAsStringSync());
    expect(pin, isNotNull, reason: 'tool/pins/flutter-linux holds one line "<url> <sha256>" of a stable Linux SDK');
    expect(pin!.group(2), version, reason: 'the pinned SDK is the version pubspec.yaml names');

    final image = File('porelo.yml').readAsStringSync();
    expect(image, contains(pin.group(1)!), reason: 'the task image fetches the same archive');
    expect(image, contains("'${pin.group(3)!}  /tmp/flutter.tar.xz'"), reason: 'and checks it against the same digest');
  });
}
