import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: I put the trial terminal away
Future<void> iPutTheTrialTerminalAway(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('unlock-done')));
  await World.settle(tester);
}
