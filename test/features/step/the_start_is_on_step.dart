import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the start is on step {'The task'}
Future<void> theStartIsOnStep(WidgetTester tester, String title) async {
  expect(World.startStepShown(tester), title);
}
