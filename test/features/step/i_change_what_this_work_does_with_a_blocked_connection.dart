import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/tiles.dart';
import '../support/world.dart';
import 'i_open_the_command_finder.dart';

/// Usage: I change what this work does with a blocked connection
Future<void> iChangeWhatThisWorkDoesWithABlockedConnection(WidgetTester tester) async {
  await iOpenTheCommandFinder(tester);
  await tester.enterText(
    find.byKey(const Key('command-query')),
    'Change what this work does with a blocked connection',
  );
  await World.settle(tester);
  await tester.tap(find.widgetWithText(ListTile, 'Change what this work does with a blocked connection'));
  await World.settle(tester);
  await followTheFinder(tester);
}
