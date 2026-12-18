import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the planning block shown is {'board'}
Future<void> thePlanningBlockShownIs(WidgetTester tester, String block) async {
  expect(World.shell.place.block, block);
}
