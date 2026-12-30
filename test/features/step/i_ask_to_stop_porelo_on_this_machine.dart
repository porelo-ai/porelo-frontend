import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/tiles.dart';
import '../support/world.dart';
import 'i_open_the_command_finder.dart';

/// Usage: I ask to stop Porelo on this machine
Future<void> iAskToStopPoreloOnThisMachine(WidgetTester tester) async {
  await iOpenTheCommandFinder(tester);
  await tester.enterText(find.byKey(const Key('command-query')), 'Stop Porelo on this machine');
  await World.settle(tester);
  await tester.tap(inTheFinder('Stop Porelo on this machine'));
  await World.settle(tester);
  await followTheFinder(tester);
}
