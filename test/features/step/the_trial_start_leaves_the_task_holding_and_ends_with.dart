import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/trial_task.dart';
import '../support/world.dart';

/// Usage: the trial start leaves the task {'checkout-2'} holding {'9a3c1f2e4b5d6a7c8e9f0a1b2c3d4e5f6a7b8c9d'} and ends with {1}
///
/// A start that made its container and then failed, without an answer.
Future<void> theTrialStartLeavesTheTaskHoldingAndEndsWith(
  WidgetTester tester,
  String task,
  String commit,
  num code,
) async {
  listTheTrialTask(task, commit);
  World.terminals.last.prints('porelo: the shell did not come up\r\n');
  await World.settle(tester);
  World.terminals.last.endsWith(code.toInt());
  await World.settle(tester);
  await tester.tap(find.byKey(const Key('unlock-done')));
  await World.settle(tester);
}
