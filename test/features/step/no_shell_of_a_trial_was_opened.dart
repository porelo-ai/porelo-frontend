import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: no shell of a trial was opened
Future<void> noShellOfATrialWasOpened(WidgetTester tester) async {
  expect(World.terminals.map((each) => each.command.join(' ')), everyElement(isNot(contains('attach'))));
  expect(World.terminals, hasLength(1), reason: 'only the start ran');
}
