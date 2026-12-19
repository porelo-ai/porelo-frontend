import 'package:flutter_test/flutter_test.dart';

import '../support/planning.dart';
import 'planning_warns_that_moving_stops_its_running_work.dart';

/// Usage: planning asks again about the work moving {id} stops
Future<void> planningAsksAgainAboutTheWorkMovingStops(WidgetTester tester, String id) async {
  // Taking the confirmation of one run for another makes this fail.
  expect(planningElement('move-warning-again'), findsOneWidget);
  await planningWarnsThatMovingStopsItsRunningWork(tester, id);
}
