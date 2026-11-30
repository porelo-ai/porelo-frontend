import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: nothing was typed into the reopened trial shell
Future<void> nothingWasTypedIntoTheReopenedTrialShell(WidgetTester tester) async {
  expect(World.terminals.last.command.join(' '), contains('task attach'));
  expect(World.terminals.last.typed.where((each) => each.contains('make')), isEmpty);
}
