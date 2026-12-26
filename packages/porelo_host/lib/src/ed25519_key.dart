import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart' show Ed25519, SimpleKeyPair;

/// An ed25519 key pair in the forms OpenSSH and a host's identity use. It never says its private half when printed.
final class Ed25519Key {
  Ed25519Key._(this.seed, this._public);

  static const _type = 'ssh-ed25519';
  static const _begin = '-----BEGIN OPENSSH PRIVATE KEY-----\n';
  static const _end = '-----END OPENSSH PRIVATE KEY-----\n';
  static const _lineLength = 70;
  static const _blockSize = 8;
  static final _magic = ascii.encode('openssh-key-v1\x00');

  /// The private half, 32 bytes.
  final List<int> seed;

  final List<int> _public;

  /// Works the public half out of the private one, [seed].
  static Future<Ed25519Key> fromSeed(List<int> seed) async =>
      _of(await Ed25519().newKeyPairFromSeed(Uint8List.fromList(seed)));

  /// Makes a new key.
  static Future<Ed25519Key> generate() async => _of(await Ed25519().newKeyPair());

  static Future<Ed25519Key> _of(SimpleKeyPair pair) async =>
      Ed25519Key._(await pair.extractPrivateKeyBytes(), (await pair.extractPublicKey()).bytes);

  /// Reads [text], an unencrypted OpenSSH private key file, or throws a [FormatException] that holds nothing of it.
  ///
  /// Each public half the file names must be the one worked out of its private half.
  static Future<Ed25519Key> read(String text) async {
    const wrong = FormatException('That is no unencrypted OpenSSH ed25519 private key.');
    try {
      if (!text.startsWith(_begin) || !text.endsWith(_end)) throw wrong;
      final outer = _Fields(
        base64Decode(text.substring(_begin.length, text.length - _end.length).replaceAll('\n', '')),
      );
      if (!_same(outer.take(_magic.length), _magic)) throw wrong;
      final plain = [for (var i = 0; i < 3; i++) latin1.decode(outer.field())];
      if (plain[0] != 'none' || plain[1] != 'none' || plain[2].isNotEmpty || outer.number() != 1) throw wrong;
      final public = outer.field();
      final inner = _Fields(outer.field());
      if (inner.number() != inner.number() || latin1.decode(inner.field()) != _type) throw wrong;
      final named = inner.field();
      final private = inner.field();
      if (private.length != 64) throw wrong;
      final key = await fromSeed(private.sublist(0, 32));
      if (!_same(public, key._blob) || !_same(named, key._public) || !_same(private.sublist(32), key._public)) {
        throw wrong;
      }
      return key;
    } on FormatException {
      // Its own words would hold the text it could not read.
      throw wrong;
    }
  }

  List<int> get _blob => _joined([ascii.encode(_type), _public]);

  /// The public half, `ssh-ed25519 BASE64` with no comment.
  String get publicLine => '$_type ${base64Encode(_blob)}';

  /// The private half as OpenSSH's own unencrypted key file.
  String get privateText {
    final check = _number(Random.secure().nextInt(1 << 32));
    final inner = [
      ...check,
      ...check,
      ..._joined([
        ascii.encode(_type),
        _public,
        [...seed, ..._public],
        const [],
      ]),
    ];
    for (var pad = 1; inner.length % _blockSize != 0; pad++) {
      inner.add(pad);
    }
    final none = ascii.encode('none');
    final file = base64Encode([
      ..._magic,
      ..._joined([none, none, const []]),
      ..._number(1),
      ..._joined([_blob, inner]),
    ]);
    return [
      _begin,
      for (var at = 0; at < file.length; at += _lineLength)
        '${file.substring(at, min(at + _lineLength, file.length))}\n',
      _end,
    ].join();
  }

  static List<int> _number(int value) => (ByteData(4)..setUint32(0, value)).buffer.asUint8List();

  static List<int> _joined(List<List<int>> fields) => [
    for (final field in fields) ...[..._number(field.length), ...field],
  ];

  static bool _same(List<int> one, List<int> other) =>
      one.length == other.length && one.indexed.every((each) => other[each.$1] == each.$2);

  @override
  String toString() => 'Ed25519Key($publicLine)';
}

/// OpenSSH's fields, each after its own length.
class _Fields {
  _Fields(this._bytes);

  final Uint8List _bytes;
  int _at = 0;

  Uint8List take(int length) {
    if (length > _bytes.length - _at) throw const FormatException();
    return _bytes.sublist(_at, _at += length);
  }

  int number() => take(4).fold(0, (value, byte) => value << 8 | byte);

  Uint8List field() => take(number());
}
