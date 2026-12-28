import 'dart:io';

import 'package:path/path.dart' as p;

import 'desk.dart';
import 'machines.dart' show openSsh;
import 'run_here.dart';

/// The kinds of key asked for, one by one: how a key of each begins, what `ssh-keyscan` calls it, and what `ssh` does.
const _kinds = [
  (begins: 'ssh-ed25519', scan: 'ed25519', ssh: 'ssh-ed25519'),
  (begins: 'ecdsa-', scan: 'ecdsa', ssh: 'ecdsa-sha2-nistp256,ecdsa-sha2-nistp384,ecdsa-sha2-nistp521'),
  (begins: 'ssh-rsa', scan: 'rsa', ssh: 'rsa-sha2-512,rsa-sha2-256'),
];

/// Asks the server at [address] for a host key and answers it in `out` as a `known_hosts` line, [hashed] or not; the
/// code is 0 where it showed one, and `err` says why it showed none. Trusts nothing.
///
/// One kind of key per connection, and none after the first key: a server counts every connection that logs nobody in,
/// and soon refuses the address for a while. A kind of the [known] keys comes first, else Ed25519; with [onlyEd25519] no
/// other is asked for, and with [allowed], the algorithms `ssh` takes there, only a kind it could use.
///
/// By `ssh-keyscan`, and on Windows by `ssh`: the `ssh-keyscan` of Windows reads no key from a server that offers the key
/// exchange OpenSSH prefers today. That `ssh` offers no login of the person's: it has no key, no agent, no
/// password and none of their settings, and it notes the key in a file of its own, which is gone afterwards.
Future<Ran> scanHostKeys(
  Future<Ran> Function(String program, List<String> arguments) run,
  String address, {
  Object port = 22,
  int seconds = 5,
  bool onlyEd25519 = false,
  Iterable<String> known = const <String>[],
  Set<String> allowed = const <String>{},
  bool hashed = false,
  Desk? on,
}) async {
  bool isKnown(({String begins, String scan, String ssh}) kind) => known.any((key) => key.startsWith(kind.begins));
  final usable = _kinds.where((kind) => allowed.isEmpty || kind.ssh.split(',').any(allowed.contains)).toList();
  final asked = usable.isEmpty ? _kinds : usable;
  final kinds = onlyEd25519 ? _kinds.take(1) : [...asked.where(isKnown), ...asked.where((kind) => !isKnown(kind))];
  if (!(on ?? desk).isWindows) {
    late Ran scan;
    for (final kind in kinds) {
      scan = await run(openSsh('ssh-keyscan', on: on), [
        ...['-T', '$seconds', '-t', kind.scan],
        if (hashed) '-H',
        ...['-p', '$port', '--', address],
      ]);
      final showed = scan.out.split('\n').any((line) => line.trim().isNotEmpty && !line.startsWith('#'));
      // A server without a key of this kind still says its version, in a comment that older ones of these programs write
      // beside their errors; one that says nothing has no other kind either.
      if (showed || !'${scan.out}\n${scan.err}'.split('\n').any((line) => line.startsWith('#'))) break;
    }
    return scan;
  }
  final directory = Directory.systemTemp.createTempSync('porelo-host-key-');
  try {
    var key = '';
    var said = '';
    for (final (index, kind) in kinds.indexed) {
      final noted = File(p.join(directory.path, 'known-$index'));
      final ran = await run(openSsh('ssh', on: on), [
        ...['-F', 'none'],
        for (final option in [
          'BatchMode=yes',
          'StrictHostKeyChecking=accept-new',
          // Quoted for a blank in the person's name; ssh reads a % as the start of a value of its own.
          'UserKnownHostsFile="${noted.path.replaceAll(r'\', '/').replaceAll('%', '%%')}"',
          'GlobalKnownHostsFile=none',
          'HashKnownHosts=${hashed ? 'yes' : 'no'}',
          'PreferredAuthentications=none',
          'PubkeyAuthentication=no',
          'IdentityAgent=none',
          'ConnectTimeout=$seconds',
          'HostKeyAlgorithms=${kind.ssh}',
        ]) ...['-o', option],
        ...['-p', '$port', '-T', '--', 'nobody@$address', 'exit'],
      ]);
      // It ends 255 either way, as nobody is let in: only the file says whether the server showed a key.
      if (noted.existsSync()) {
        key = noted.readAsStringSync();
        break;
      }
      said = ran.err.replaceFirst('banner exchange: Connection to UNKNOWN port -1: ', '');
      // A server without a key of this kind may have one of the next; one that does not answer has none.
      if (!said.contains('no matching host key type')) break;
    }
    return (code: key.isEmpty ? 1 : 0, out: key, err: key.isEmpty ? said : '');
  } finally {
    try {
      directory.deleteSync(recursive: true);
    } on FileSystemException {
      // It holds public keys alone.
    }
  }
}
