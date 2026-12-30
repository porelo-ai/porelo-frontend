import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: the appearance is {'dark'}
Future<void> theAppearanceIs(WidgetTester tester, String appearance) async {
  expect(World.themeInUse(tester).brightness, appearance == 'dark' ? Brightness.dark : Brightness.light);
}
