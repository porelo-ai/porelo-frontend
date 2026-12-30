import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: the fetch fails saying {'fatal: Could not read from remote repository.'}
Future<void> theFetchFailsSaying(WidgetTester tester, String words) async {
  World.terminals.last
    ..prints('$words\r\n')
    ..endsWith(128);
  await World.settle(tester);
  // Left open for git's words to be read, then put away as a person does.
  await tester.tap(find.byKey(const Key('unlock-done')));
  await World.settle(tester);
}
