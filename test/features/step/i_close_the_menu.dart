import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: I close the menu
Future<void> iCloseTheMenu(WidgetTester tester) async {
  for (var tries = 0; tries < 3 && find.byType(MenuItemButton).evaluate().isNotEmpty; tries++) {
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await World.settle(tester);
  }
  expect(find.byType(MenuItemButton), findsNothing);
}
