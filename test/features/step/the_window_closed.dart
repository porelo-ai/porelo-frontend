import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the window closed
Future<void> theWindowClosed(WidgetTester tester) async {
  // A page that holds the close behind a question of its own, or cancels it, makes this fail.
  expect(World.closing, isNotNull);
  expect(await World.closing, AppExitResponse.exit);
}
