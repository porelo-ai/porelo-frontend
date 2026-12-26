import 'dart:convert';

import 'host_record.dart' show checkedEd25519;

/// Said by `up` where the identity it was told of does not lie on the server any more, so it has to be brought again.
const identityNotThere = 'The identity is no longer on the server';

/// An identity `bring-identity` put on a new server, as its last line names it and as `up` is told of it: the digest it
/// is checked by and the public host key the server answers with once it is set up. Never a private key.
final class BroughtIdentity {
  const BroughtIdentity._(this.sha256, this.sshHostKey);

  /// Checks both parts, or throws a [FormatException].
  factory BroughtIdentity({required String sha256, required String sshHostKey}) {
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(sha256)) throw const FormatException('The identity has no SHA-256.');
    return BroughtIdentity._(sha256, checkedEd25519(sshHostKey));
  }

  /// Reads the last line of `bring-identity`.
  factory BroughtIdentity.read(String line) {
    final value = jsonDecode(line);
    if (value case {'identity_sha256': final String sha256, 'ssh_host_key': final String key}) {
      return BroughtIdentity(sha256: sha256, sshHostKey: key);
    }
    throw const FormatException('That is no brought identity.');
  }

  /// The SHA-256 of the identity's file.
  final String sha256;

  /// Its ed25519 host key, `ssh-ed25519 BASE64` with no comment.
  final String sshHostKey;

  /// The last line of `bring-identity`.
  String get line => jsonEncode({'identity_sha256': sha256, 'ssh_host_key': sshHostKey});

  /// What `up` is told of it.
  List<String> get arguments => ['--identity-sha256', sha256, '--identity-key', sshHostKey];
}
