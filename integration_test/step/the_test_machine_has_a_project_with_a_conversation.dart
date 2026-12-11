import 'package:flutter_test/flutter_test.dart';

import '../support/matrix.dart';
import '../support/project_file.dart';
import '../support/remote.dart';

/// Why this machine cannot hold a conversation at all, or null where it can. Set here, read by the
/// scenario's other steps, which then do nothing: a skip says so in the report, a pass would lie.
String? noConversationHere;

/// Usage: the test machine has a project {'e2e-mx'} with a conversation
Future<void> theTestMachineHasAProjectWithAConversation(WidgetTester tester, String name) async {
  final found = await matrixInTheAccount() ? 'yes' : 'no';
  noConversationHere = found == 'yes' ? null : 'the Matrix transport could not be installed here';
  if (noConversationHere != null) {
    markTestSkipped(noConversationHere!);
    return;
  }
  removeAfterwards(
    remove: '${stoppingAndRemoving(containersOf(name, 'write'))}${removingTheWork(containerOf(name, 'write'), name)}',
    leftOver: listingTheWork,
    read: workListed,
    names: containersOf(name, 'write'),
  );
  await onTheTestMachine('''
$readingPoreloJson
set -eu
PATH="\$HOME/.local/bin:\$PATH"
${stoppingAndRemoving(containersOf(name, 'write'), force: false)}porelo project remove $name >/dev/null 2>&1 || true
${removingTheProjectFiles(name)}
repo="\$HOME/$name"; git init -q --bare -b main "\$repo-backend.git"
${writingTheProjectFile(name, '''
${projectFile(name, backend: '\$repo-backend.git')}
mail:
  transports:
    matrix: {}
  peers:
    person: { address: "matrix:", trust: external }''')}
agents=\$(porelo agents --json | porelo_listed agents name)
agent=\$(head -n 1 <<<"\$agents")
porelo task start -p $name -r backend \${agent:+--agent "\$agent"} --attach shell --no-gate --detach write >/dev/null
''');
}
