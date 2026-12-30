import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';

import '../support/tiles.dart';
import '../support/world.dart';
import 'i_open_the_command_finder.dart';

/// Usage: I read the log {'agent.log'}
Future<void> iReadTheLog(WidgetTester tester, String log) async {
  await iOpenTheCommandFinder(tester);
  await tester.enterText(find.byKey(const Key('command-query')), 'Read one of its logs');
  await World.settle(tester);
  await tester.tap(inTheFinder('Read one of its logs'));
  await World.settle(tester);
  await followTheFinder(tester);

  // Without the list of them there is one log to read, and it is open already.
  if (!World.backend.whatItIs.capabilities.offers(PoreloFunction.taskHistory)) return;

  // Chosen from what the daemon says the task has, never typed: which files exist depends on
  // what the task started, and only that end knows.
  await tester.tap(inTheFinder(log));
  await World.settle(tester);
}
