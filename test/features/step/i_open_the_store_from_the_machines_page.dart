import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/tiles.dart';
import '../support/world.dart';

/// Usage: I open the store from the machine's page
///
/// What the page offers first while its store is shut or missing.
Future<void> iOpenTheStoreFromTheMachinesPage(WidgetTester tester) async {
  // Already there, the page is left as it stands: going there again would read the machine anew.
  final page = find.byKey(ValueKey('machine-page ${World.machines.current.name}'));
  if (page.evaluate().isEmpty) await toTheMachinesPage(tester, World.machines.current.name);
  await World.tapInView(tester, 'machine-signal-action');
}
