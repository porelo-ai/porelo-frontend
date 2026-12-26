import 'package:flutter_test/flutter_test.dart';

import '../support/lima_run.dart';
import '../support/remote.dart';
import '../support/story_play.dart';

/// Usage: the vault in that VM is open
///
/// With the passphrase typed into the setup, so it is shown to be the vault's. It goes there in the script, which ssh
/// takes on its standard input, and lies in the memory of the VM until porelo has read it.
Future<void> theVaultInThatVmIsOpen(WidgetTester tester) => played(tester, 'lima-vault Its vault is opened', () async {
  await onTheTestMachine('''
set -eu
umask 077
f="\$XDG_RUNTIME_DIR/lima-run-passphrase"
trap 'rm -f "\$f"' EXIT
printf %s '${LimaRun.passphrase}' > "\$f"
porelo vault unlock --for=30m --passphrase-command="cat \$f" >/dev/null
porelo vault status >/dev/null || { echo "the vault is not open after opening it" >&2; exit 1; }
''');
});
