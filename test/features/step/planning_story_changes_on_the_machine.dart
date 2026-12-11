import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: planning story {id} changes on the machine
///
/// Another window renames the story, so the planner holds it at a version other than the one the board shows.
Future<void> planningStoryChangesOnTheMachine(WidgetTester tester, String id) async {
  World.planning.changeElsewhere('checkout', id);
}
