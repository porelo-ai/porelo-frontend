import 'package:flutter/foundation.dart';
import 'package:porelo_host/porelo_host.dart' show BroughtIdentity;

/// What this computer keeps of a server's identity beside its setup: where the person keeps it, and which one was
/// brought back onto a new server. Never a private key.
@immutable
class SetupIdentity {
  /// Keeps only public facts.
  const SetupIdentity({this.offered = false, this.file = '', this.older = false, this.brought});

  /// Whether the person was offered to keep it and has not answered yet.
  final bool offered;

  /// The KeePassXC file it is kept in, or that it is brought back from; empty for none.
  final String file;

  /// Whether the server's identity grew since it was kept in [file].
  final bool older;

  /// The identity put on the server for a setup that has not taken it in yet.
  final BroughtIdentity? brought;

  /// Reads what was stored; an absent value says nothing is known. Throws a [FormatException] for anything unreadable.
  factory SetupIdentity.read(Object? value) {
    if (value == null) return const SetupIdentity();
    if (value case {'offered': final bool offered, 'file': final String file, 'older': final bool older}
        when !file.contains('\x00')) {
      final brought = switch ((value['sha256'], value['hostKey'])) {
        (null, null) => null,
        (final String sha256, final String key) => BroughtIdentity(sha256: sha256, sshHostKey: key),
        _ => throw const FormatException('The kept setup names an identity in part.'),
      };
      return SetupIdentity(offered: offered, file: file, older: older, brought: brought);
    }
    throw const FormatException('What the kept setup says of the identity cannot be read.');
  }

  /// Whether there is nothing to store.
  bool get isEmpty => !offered && file.isEmpty && !older && brought == null;

  /// The public facts as they are stored.
  Map<String, Object?> get stored => {
    'offered': offered,
    'file': file,
    'older': older,
    if (brought case final brought?) ...{'sha256': brought.sha256, 'hostKey': brought.sshHostKey},
  };
}
