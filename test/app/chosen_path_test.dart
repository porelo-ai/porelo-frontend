import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/porelo_block.dart' show BlockRefusal;
import 'package:porelo_frontend/src/app/chosen_path.dart';

void main() {
  final refused = throwsA(isA<BlockRefusal>().having((each) => each.name, 'name', 'NotAFile'));

  // Harm: what a person saves goes to a device and is gone, or a block waits for ever on a serial port.
  test('a name Windows keeps for a device is refused there, in any folder and with any ending', () {
    for (final name in const ['NUL', 'nul.png', 'Com1', 'LPT9.tar.gz', 'con ', 'aux:', 'COM\u00b9', r'CONOUT$']) {
      for (final path in ['C:\\Users\\person\\$name', 'C:/Users/person/$name', name]) {
        expect(() => wouldReplaceAFile(path, windows: true), refused, reason: 'saving to $path');
        expect(() => refuseUnlessAFile(path, windows: true), refused, reason: 'reading $path');
      }
    }
    expect(() => wouldReplaceAFile(r'\\.\PhysicalDrive0', windows: true), refused);
    expect(() => wouldReplaceAFile('C:NUL', windows: true), refused, reason: 'a drive before the name');
  });

  // Harm: a person cannot save under an ordinary name.
  test('a name that only resembles a device is taken', () {
    for (final name in const ['null.png', 'console.txt', 'com10.log', 'my.nul', 'auxiliary']) {
      expect(wouldReplaceAFile('/nowhere/at/all/$name', windows: true), isFalse, reason: name);
    }
    expect(
      wouldReplaceAFile(r'\\wsl.localhost\Ubuntu\home\person\aux.c', windows: true),
      isFalse,
      reason: 'a share holds no devices',
    );
  });

  // Harm: a person on Linux cannot save under a name only Windows keeps.
  test('elsewhere the name is a plain one', () {
    expect(wouldReplaceAFile('/nowhere/at/all/NUL'), isFalse);
  }, skip: Platform.isWindows ? 'Windows opens a device for it' : false);
}
