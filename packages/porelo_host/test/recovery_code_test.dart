import 'dart:math';

import 'package:porelo_host/src/recovery_code.dart';
import 'package:test/test.dart';

const _alphabet = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

void main() {
  final random = Random(1);
  final seeds = [
    List.filled(32, 0),
    List.filled(32, 255),
    for (var i = 0; i < 20; i++) [for (var byte = 0; byte < 32; byte++) random.nextInt(256)],
  ];

  // Harm: a code on a paper in a drawer is not read any more, or brings back another key.
  test('a code written down is read again, and its form never changes', () {
    // Worked out by another program from the same rule.
    const written = '000G4 40R4F 0M30Y E209X 185GE R38EY 1W81B 24GK1 2GAHJ C5RR3 34D18 P70XC 3RFGT';
    final counted = List.generate(32, (index) => index);
    expect(RecoveryCode.of(counted).join(' '), written);
    expect(RecoveryCode.read(written.toLowerCase().split(' ')), counted);
    for (final seed in seeds) {
      expect(RecoveryCode.read(RecoveryCode.of(seed)), seed);
    }
  });

  // Harm: a typing error is found only at the end of 65 characters, with no word on where it is.
  test('every single wrong character and every exchange of neighbors is found in its group', () {
    for (final seed in seeds) {
      for (final (index, group) in RecoveryCode.of(seed).indexed) {
        for (var place = 0; place < group.length; place++) {
          for (final other in _alphabet.split('')) {
            if (other == group[place]) continue;
            expect(RecoveryCode.checks(index + 1, group.replaceRange(place, place + 1, other)), isFalse);
          }
          if (place > 0 && group[place] != group[place - 1]) {
            final exchanged = group.replaceRange(place - 1, place + 1, '${group[place]}${group[place - 1]}');
            expect(RecoveryCode.checks(index + 1, exchanged), isFalse, reason: '$group $exchanged');
          }
        }
      }
    }
  });

  // Harm: two groups read in the wrong order pass, and only the whole code is refused.
  test('two groups exchanged are both found, and a code cut short is none', () {
    final code = RecoveryCode.of(seeds.last);
    for (var one = 0; one < code.length; one++) {
      for (var other = 0; other < code.length; other++) {
        expect(RecoveryCode.checks(one + 1, code[other]), one == other || code[one] == code[other] && one == other);
      }
    }
    expect(RecoveryCode.read(code.sublist(1)), isNull);
    for (final odd in ['', 'ABCD', 'ABCDEF', 'ABCD!', 'ILOU0']) {
      expect(RecoveryCode.checks(1, odd), isFalse);
    }
  });
}
