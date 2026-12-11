import 'package:flutter_test/flutter_test.dart';

import '../support/remote.dart';

/// Usage: the task {'porelo-e2e-talk_e2e-talk'} and the project {'e2e-talk'} are removed again
Future<void> theTaskAndTheProjectAreRemovedAgain(WidgetTester tester, String task, String project) async {
  await onTheTestMachine('''
PATH="\$HOME/.local/bin:\$PATH"
set -e
porelo task stop "$task" >/dev/null
porelo task remove --force "$task" >/dev/null
porelo project remove "$project" >/dev/null
${removingTheProjectFiles(project)}
''');
  final left = await onTheTestMachine('PATH="\$HOME/.local/bin:\$PATH"; $listingTheTasksAndProjects');
  final listed = tasksAndProjectsListed(left);
  expect(listed, isNot(contains(task)), reason: left);
  expect(listed, isNot(contains(project)), reason: '$project is still listed: $left');
}
