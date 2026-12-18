import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: I let the repositories come from {'From my forges'}
Future<void> iLetTheRepositoriesComeFrom(WidgetTester tester, String way) async {
  await tester.tap(find.widgetWithText(ChoiceChip, way));
  await World.settle(tester);
}
