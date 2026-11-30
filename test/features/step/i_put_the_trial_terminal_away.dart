import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: I put the trial terminal away
Future<void> iPutTheTrialTerminalAway(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('unlock-done')));
  await World.settle(tester);
}
