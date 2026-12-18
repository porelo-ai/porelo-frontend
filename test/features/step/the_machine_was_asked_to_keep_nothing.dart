import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the machine was asked to keep nothing
Future<void> theMachineWasAskedToKeepNothing(WidgetTester tester) async {
  expect(World.backend.sources.asked, isNotEmpty);
  expect(World.backend.sources.asked.where((each) => each.startsWith('KeepSubtreeSource')), isEmpty);
}
