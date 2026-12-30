import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: I stay
Future<void> iStay(WidgetTester tester) async {
  await tester.tap(find.widgetWithText(TextButton, 'Stay'));
  await World.settle(tester);
}
