import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/trial_task.dart';
import '../support/world.dart';

/// Usage: the trial start answers the task {'checkout-2'} holding {'9a3c1f2e4b5d6a7c8e9f0a1b2c3d4e5f6a7b8c9d'}
///
/// As `porelo task start --detach --json` does once the container stands: its words on standard error, the one object
/// on standard output, then exit 0, the machine listing the task; then its terminal is put away.
Future<void> theTrialStartAnswersTheTaskHolding(WidgetTester tester, String task, String commit) async {
  listTheTrialTask(task, commit);
  await answer(tester, task, commit);
}

/// Prints the start's answer for [task] at [commit], ends it well and puts its terminal away.
Future<void> answer(WidgetTester tester, String task, String commit) async {
  World.terminals.last
    ..prints('Starting $task\r\n')
    ..prints('{"task": "$task", "commit": "$commit", "mode": "SHELL", "noAgent": true}\r\n');
  // What it printed reaches the terminal before its end, as a pty's output does.
  await World.settle(tester);
  World.terminals.last.endsWith(0);
  await World.settle(tester);
  await tester.tap(find.byKey(const Key('unlock-done')));
  await World.settle(tester);
}
