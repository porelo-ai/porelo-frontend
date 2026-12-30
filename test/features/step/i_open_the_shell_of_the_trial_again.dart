import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: I open the shell of the trial again
Future<void> iOpenTheShellOfTheTrialAgain(WidgetTester tester) async {
  final button = find.byKey(const Key('review-trial-shell'));
  await tester.ensureVisible(button);
  await World.settle(tester);
  await tester.tap(button);
  await World.settle(tester);
}
