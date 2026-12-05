import 'remote.dart';

/// Makes sure the test machine's account can carry a project's messages over Matrix: the Matrix adapter
/// and the homeserver's unit, where the machine has neither, taken unprivileged from the published
/// packages into the account, each checked against the index's SHA256, as the filter is; never over
/// what is installed. The unit runs the adapter from the account's copy. Answers whether the
/// adapter is there afterwards.
///
/// Matrix is the transport that keeps a conversation today; a project without one has no peers at
/// all, so every scenario that messages needs it.
Future<bool> matrixInTheAccount() async =>
    await onTheTestMachine(
      unpackPorelo +
          r'''
set -eu
data="${XDG_DATA_HOME:-$HOME/.local/share}/porelo"; units="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
# Porelo runs an adapter only as adapters/<name>/adapter, the account's before the packaged one.
adapter=adapters/matrix/adapter
if [ ! -x "/usr/libexec/porelo/$adapter" ] && [ ! -x "$data/$adapter" ]; then
  for package in porelo-message-transport-matrix porelo-matrix-homeserver; do
    work=$(mktemp -d)
    unpack_porelo "$package" "$work/x"
    case $package in
      porelo-message-transport-matrix) (umask 022 && install -D -m 755 "$work/x/usr/libexec/porelo/$adapter" "$data/$adapter");;
      *) mkdir -p "$units/porelo-matrix-homeserver.service.d"
         install -m 644 "$work/x/usr/lib/systemd/user/porelo-matrix-homeserver.service" "$units/"
         printf '[Service]\nExecStartPre=\nExecStartPre=%s/%s homeserver-token\n' \
           "$data" "$adapter" > "$units/porelo-matrix-homeserver.service.d/account.conf"
         systemctl --user daemon-reload;;
    esac
    rm -rf "$work"
  done
fi
[ -x "/usr/libexec/porelo/$adapter" ] || [ -x "$data/$adapter" ] && echo yes || echo no
''',
    ) ==
    'yes';
