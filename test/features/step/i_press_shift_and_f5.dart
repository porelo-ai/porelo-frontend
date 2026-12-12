import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: I press Shift and F5
Future<void> iPressShiftAndF5(WidgetTester tester) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyEvent(LogicalKeyboardKey.f5);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  await World.settle(tester);
}
