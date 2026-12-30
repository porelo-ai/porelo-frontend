import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/connections_menu.dart';
import '../support/world.dart';

/// Usage: removing stands in the menu of {'key-github'}
Future<void> removingStandsInTheMenuOf(WidgetTester tester, String id) async {
  expect(find.text('Remove…'), findsNothing, reason: 'removing stands in the view itself');
  await openTheMenuOf(tester, id);
  expect(tester.widget<MenuItemButton>(credentialMenuEntry('remove-credential $id')).enabled, isTrue);
  await tester.sendKeyEvent(LogicalKeyboardKey.escape);
  await World.settle(tester);
}
