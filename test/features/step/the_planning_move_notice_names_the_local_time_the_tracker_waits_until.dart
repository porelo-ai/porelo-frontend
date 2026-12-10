import 'package:flutter_test/flutter_test.dart';

import '../support/planning.dart';
import '../support/tracker_wait.dart';

/// Usage: the planning move notice names the local time the tracker waits until
Future<void> thePlanningMoveNoticeNamesTheLocalTimeTheTrackerWaitsUntil(WidgetTester tester) async {
  // The hour and minute in this computer's own zone, worked out here and not by the screen's own formatter: a notice
  // with no time, or with the UTC time wherever the zone is not UTC, makes this fail.
  final local = DateTime.parse(trackerUntil).toLocal();
  String two(int value) => value.toString().padLeft(2, '0');
  expect(planningText(tester, planningElement('move-notice')), contains('${two(local.hour)}:${two(local.minute)}'));
}
