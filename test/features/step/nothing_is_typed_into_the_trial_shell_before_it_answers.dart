import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: nothing is typed into the trial shell before it answers
Future<void> nothingIsTypedIntoTheTrialShellBeforeItAnswers(WidgetTester tester) async {
  expect(World.terminals.last.typed.where((each) => each.contains('make')), isEmpty);
}
