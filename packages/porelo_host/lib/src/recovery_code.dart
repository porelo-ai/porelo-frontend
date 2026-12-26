/// A server's recovery code: the 32 bytes of its ed25519 host key as 13 groups of five characters, to be written down
/// by hand and typed again.
///
/// Four characters of a group carry the key and the fifth checks them and the group's place, so one wrong character, two
/// neighbors exchanged within a group and two groups exchanged are always found, each by the number of its group.
abstract final class RecoveryCode {
  /// How many groups a code has.
  static const groups = 13;

  // Without I, L, O and U, which are misread.
  static const _alphabet = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
  static const _bits = 5;
  static const _carrying = 4;
  static const _keyBytes = 32;
  static const _spare = groups * _carrying * _bits - _keyBytes * 8;

  /// The groups that write [seed] down, in their order.
  static List<String> of(List<int> seed) {
    if (seed.length != _keyBytes) throw const FormatException('A recovery code carries 32 bytes.');
    final all = seed.fold(BigInt.zero, (number, byte) => (number << 8) | BigInt.from(byte)) << _spare;
    final values = [
      for (var at = groups * _carrying - 1; at >= 0; at--) ((all >> (at * _bits)) & BigInt.from(31)).toInt(),
    ];
    return [
      for (var number = 1; number <= groups; number++)
        _written(number, values.sublist((number - 1) * _carrying, number * _carrying)),
    ];
  }

  static String _written(int number, List<int> values) =>
      [...values, _check(number, values)].map((value) => _alphabet[value]).join();

  /// What checks [values] in the group [number]: each place weighs differently in the field of 32 elements, and the
  /// number is added.
  static int _check(int number, List<int> values) {
    var sum = 0;
    for (final value in values) {
      sum = (sum ^ value) << 1;
      if (sum > 31) sum ^= 0x25; // x^5 + x^2 + 1, which has no factor
    }
    return sum ^ number;
  }

  /// Whether [typed], in either case, checks as the group [number].
  static bool checks(int number, String typed) => _values(number, typed) != null;

  static List<int>? _values(int number, String typed) {
    final values = [for (final sign in typed.trim().toUpperCase().split('')) _alphabet.indexOf(sign)];
    if (values.length != _carrying + 1 || values.contains(-1)) return null;
    final carried = values.sublist(0, _carrying);
    return values.last == _check(number, carried) ? carried : null;
  }

  /// The 32 bytes that [typed], all groups in their order, write down, or null where one does not check.
  static List<int>? read(List<String> typed) {
    if (typed.length != groups) return null;
    var all = BigInt.zero;
    for (final (index, group) in typed.indexed) {
      final values = _values(index + 1, group);
      if (values == null) return null;
      for (final value in values) {
        all = (all << _bits) | BigInt.from(value);
      }
    }
    if (all & ((BigInt.one << _spare) - BigInt.one) != BigInt.zero) return null;
    all >>= _spare;
    return [for (var at = _keyBytes - 1; at >= 0; at--) ((all >> (at * 8)) & BigInt.from(255)).toInt()];
  }
}
