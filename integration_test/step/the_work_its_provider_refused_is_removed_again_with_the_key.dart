import 'package:flutter_test/flutter_test.dart';

import '../support/remote.dart';
import 'work_on_the_test_machine_was_started_with_a_key_its_provider_refuses.dart';

/// Usage: the work its provider refused is removed again, with the key {'provider-a'}
Future<void> theWorkItsProviderRefusedIsRemovedAgainWithTheKey(WidgetTester tester, String entry) async {
  await onTheTestMachine('''
PATH="\$HOME/.local/bin:\$PATH"
set -e
porelo task remove --force $refusedTask >/dev/null
porelo project remove $refusedByItsProvider >/dev/null
${removingTheProjectFiles(refusedByItsProvider)}
porelo vault remove --without-revoking $entry >/dev/null
''');
  final left = await onTheTestMachine('PATH="\$HOME/.local/bin:\$PATH"; $listingTheTasksAndProjects');
  expect(tasksAndProjectsListed(left), isNot(contains(refusedTask)), reason: left);
  final held = await onTheTestMachine('PATH="\$HOME/.local/bin:\$PATH"; porelo vault list --json');
  expect(namesListedAsJson(held), isNot(contains(entry)), reason: 'the vault still holds $entry: $held');
}
