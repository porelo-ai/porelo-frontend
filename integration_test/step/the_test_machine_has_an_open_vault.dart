import 'package:flutter_test/flutter_test.dart';

import '../support/remote.dart';

/// Usage: the test machine has an open vault
Future<void> theTestMachineHasAnOpenVault(WidgetTester tester) async {
  // Made there when there is none, with a passphrase kept owner-only in that account and never
  // printed; opened for as long as a run takes. Whether there is one is asked of the machine. The
  // account's own porelo first on PATH, as a login shell would put it, since a script over ssh gets
  // none.
  await onTheTestMachine(r'''
set -eu
PATH="$HOME/.local/bin:$PATH"
umask 077
f="$HOME/.config/porelo-walk/vault-passphrase"
mkdir -p "$(dirname "$f")"
[ -f "$f" ] || head -c 32 /dev/urandom | base64 -w0 > "$f"
# Asked of 'vault status', never read off unlock's exit code: 'vault unlock' answers 0 on an account with no vault
# at all. Its exit code says it: 0 open, 3 shut, 4 no vault; any other is a fault and fails here.
s=0; porelo vault status >/dev/null 2>&1 || s=$?
case $s in
0 | 3) ;;
4) porelo vault init --passphrase-command="cat $f" >/dev/null ;;
*) echo "porelo vault status answered $s, which is neither open, shut nor no vault" >&2; exit 1 ;;
esac
porelo vault unlock --for=15m --passphrase-command="cat $f" >/dev/null
s=0; porelo vault status >/dev/null 2>&1 || s=$?
[ "$s" = 0 ] || { echo "the vault is not open after opening it: porelo vault status answered $s" >&2; exit 1; }
''');
}
