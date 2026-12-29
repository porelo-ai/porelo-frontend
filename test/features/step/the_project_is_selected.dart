import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: the project {'checkout'} is selected
Future<void> theProjectIsSelected(WidgetTester tester, String project) async {
  // No list marks a project: what is acted on is the one the commands take.
  expect(World.fleet.selectedProject?.name, project);
}
