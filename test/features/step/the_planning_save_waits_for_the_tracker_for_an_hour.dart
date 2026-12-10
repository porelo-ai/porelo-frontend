import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_planning/planning_fake.dart';

import '../support/tracker_wait.dart';
import '../support/world.dart';

/// Usage: the planning save waits for the tracker for an hour
Future<void> thePlanningSaveWaitsForTheTrackerForAnHour(WidgetTester tester) async {
  // From the real clock, as the planner sets it: a fixed time would already have passed on a later run.
  final until = DateTime.now().toUtc().add(const Duration(hours: 1));
  trackerUntil = '${until.toIso8601String().substring(0, 19)}Z';
  World.planning.refusedStory = null;
  World.planning.moveFailure = mockRefusal('org.fuin.porelo.Tasks1.Busy', {
    'repository': 'porelo',
    'until': trackerUntil,
    'detail': 'The tracker limited this save; the planner sends it again after $trackerUntil.',
  });
}
