import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/tiles.dart';
import '../support/world.dart';

/// Usage: I select the work {'porelo-checkout-shell'}
Future<void> iSelectTheWork(WidgetTester tester, String work) async {
  await toTheTile(tester, work);
  await tapOnScreen(tester, find.descendant(of: tileFor(work), matching: find.byKey(const Key('tile-headline'))));
  await World.settle(tester);
  // Pressing a row also folds it, and what is selected is what is read next.
  await toTheTile(tester, work);
}
