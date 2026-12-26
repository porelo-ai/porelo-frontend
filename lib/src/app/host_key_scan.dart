import 'dart:io';

import 'package:path/path.dart' as p;

import 'desk.dart';
import 'machines.dart' show openSsh;
import 'run_here.dart';

/// The key types asked for one by one where `ssh` reads them, as it takes only one per connection.
const _types = [
  'ssh-ed25519',
  'ecdsa-sha2-nistp256,ecdsa-sha2-nistp384,ecdsa-sha2-nistp521',
  'rsa-sha2-512,rsa-sha2-256',
];

/// Asks the server at [address] for its host keys and answers them in `out` as `known_hosts` lines, [hashed] or not; the
/// code is 0 where it showed one, and `err` says why it showed none. Trusts nothing.
///
/// By `ssh-keyscan`, and on Windows by `ssh`: the `ssh-keyscan` of Windows reads no key from a server that offers the key
/// exchange OpenSSH prefers today. That `ssh` offers no login of the person's: it has no key, no agent, no
/// password and none of their settings, and it notes the key in a file of its own, which is gone afterwards.
///
/// With [anyKey] one key is enough; with [onlyEd25519] no other type is asked for.
Future<Ran> scanHostKeys(
  Future<Ran> Function(String program, List<String> arguments) run,
  String address, {
  Object port = 22,
  int seconds = 5,
  bool onlyEd25519 = false,
  bool anyKey = false,
  bool hashed = false,
  Desk? on,
}) async {
  if (!(on ?? desk).isWindows) {
    return run(openSsh('ssh-keyscan', on: on), [
      ...['-T', '$seconds'],
      if (onlyEd25519) ...['-t', 'ed25519'],
      if (hashed) '-H',
      ...['-p', '$port', '--', address],
    ]);
  }
  final directory = Directory.systemTemp.createTempSync('porelo-host-key-');
  try {
    final keys = StringBuffer();
    var said = '';
    for (final (index, types) in (onlyEd25519 ? _types.take(1) : _types).indexed) {
      final known = File(p.join(directory.path, 'known-$index'));
      final asked = await run(openSsh('ssh', on: on), [
        ...['-F', 'none'],
        for (final option in [
          'BatchMode=yes',
          'StrictHostKeyChecking=accept-new',
          // Quoted for a blank in the person's name; ssh reads a % as the start of a value of its own.
          'UserKnownHostsFile="${known.path.replaceAll(r'\', '/').replaceAll('%', '%%')}"',
          'GlobalKnownHostsFile=none',
          'HashKnownHosts=${hashed ? 'yes' : 'no'}',
          'PreferredAuthentications=none',
          'PubkeyAuthentication=no',
          'IdentityAgent=none',
          'ConnectTimeout=$seconds',
          'HostKeyAlgorithms=$types',
        ]) ...['-o', option],
        ...['-p', '$port', '-T', '--', 'nobody@$address', 'exit'],
      ]);
      // It ends 255 either way, as nobody is let in: only the file says whether the server showed a key.
      if (known.existsSync()) {
        keys.write(known.readAsStringSync());
        if (anyKey) break;
      } else {
        said = asked.err.replaceFirst('banner exchange: Connection to UNKNOWN port -1: ', '');
        // A server without a key of this type may have one of the next; one that does not answer has none.
        if (!said.contains('no matching host key type')) break;
      }
    }
    return (code: keys.isEmpty ? 1 : 0, out: '$keys', err: keys.isEmpty ? said : '');
  } finally {
    try {
      directory.deleteSync(recursive: true);
    } on FileSystemException {
      // It holds public keys alone.
    }
  }
}
