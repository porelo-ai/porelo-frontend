import 'package:path/path.dart' as path;

import 'remote.dart' show RemoteResult;

/// Where a host's identity lies on the server until its play takes it.
const identityPlace = '/etc/porelo-host/setup/identity.json';

/// Said where an identity could not be taken away again.
const identityMayBeLeft = 'The host identity may still lie in $identityPlace on the host: remove it there as root.';

/// The setup folder is there and is not root's alone.
const identityFolderForeign = 3;

/// No identity lies at [identityPlace].
const identityMissing = 4;

/// Another identity than the one asked for lies at [identityPlace].
const identityAnother = 5;

/// Where an identity lies while it is sent: never at its place before it is whole.
const _stage = '$identityPlace.part';

/// Makes the setup folder root's alone where it is missing, and refuses one that is a link, or another's: checked
/// before anything is made, so nothing goes through a link another account placed.
const identityFolder = r'''set -e
test ! -L /etc/porelo-host && test ! -L /etc/porelo-host/setup
install -d -o root -g root -m 0755 /etc/porelo-host
install -d -o root -g root -m 0700 /etc/porelo-host/setup
test -d /etc/porelo-host/setup && test ! -L /etc/porelo-host/setup
test "$(stat -c '%u:%a' /etc/porelo-host/setup)" = '0:700'
''';

final _names =
    'place=${path.posix.dirname(identityPlace)}\n'
    'file=$identityPlace\n'
    'stage=$_stage\n';

/// The checks that the setup folder is still root's alone, in a shell where `$place` names it.
const _placeIsRoots =
    r'''test -d "$place" && test ! -L "$place" && test ! -L "$(dirname "$place")" && '''
    r'''test "$(stat -c '%u:%a' "$place")" = '0:700' ''';

String _hasDigest(String name, String digest) => 'test "\$(sha256sum < "\$$name" | cut -d " " -f 1)" = $digest';

/// Writes the identity from standard input as root's alone, into the folder checked again, and puts it at its place once
/// its [digest] is right: never through a file on this computer, and never as an argument.
///
/// Whatever ends it before, a broken connection included, leaves no part of it.
String identityInstall(String digest) =>
    '${_names}set -e\n'
    'umask 077\n'
    '$_placeIsRoots\n'
    r'''test ! -L "$file"
test ! -L "$stage"
trap 'rm -f "$stage"' EXIT
trap 'exit 1' HUP INT TERM
rm -f "$file" "$stage"
cat > "$stage"
chown root:root "$stage"
chmod 0600 "$stage"
'''
    '${_hasDigest('stage', digest)}\n'
    r'''mv "$stage" "$file"
''';

/// Removes whatever identity lies there, only where its folder is still root's alone, so never through a link.
final identityRemoval =
    '${_names}if $_placeIsRoots; then rm -f $identityPlace $_stage; else exit $identityFolderForeign; fi\n';

/// Removes the identity of [digest] alone and leaves another one: no setup takes away what another one brought.
///
/// Where none lies there it is done. One still being written is waited for, since its end would put it there.
String identityRemovalOf(String digest) =>
    '${_names}if test ! -e "\$place" && test ! -L "\$place"; then exit 0; fi\n'
    'if $_placeIsRoots; then :; else exit $identityFolderForeign; fi\n'
    r'''tries=0
while test -e "$stage" && test "$tries" -lt 10; do sleep 1; tries=$((tries + 1)); done
rm -f "$stage" || exit 1
'''
    'if test -f "\$file" && test ! -L "\$file" && ${_hasDigest('file', digest)}; then rm -f "\$file"; fi\n';

/// Checks, changing nothing, that the identity of [digest] lies there as root's alone.
String identityCheck(String digest) =>
    '${_names}if test ! -e "\$file" && test ! -L "\$file"; then exit $identityMissing; fi\n'
    'if $_placeIsRoots; then :; else exit $identityFolderForeign; fi\n'
    'test -f "\$file" && test ! -L "\$file" && test "\$(stat -c \'%u:%a\' "\$file")" = \'0:600\' && '
    '${_hasDigest('file', digest)} || exit $identityAnother\n';

/// Why ssh reached no login, in this program's own words: what a server says could hold a key.
String sshReachedNothing(RemoteResult result) {
  final said = result.stderr;
  if (said.contains('Host key verification failed') || said.contains('HOST IDENTIFICATION HAS CHANGED')) {
    return 'it answers with another SSH host key';
  }
  if (said.contains('Permission denied')) return 'it refused the login as root';
  if (said.contains('timed out')) return 'it gave no answer in time';
  return 'this computer does not reach it';
}
