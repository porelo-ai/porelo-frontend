import 'package:flutter_test/flutter_test.dart';

import 'i_hold_planning_story_over.dart';

/// Usage: I hold planning story {id} over the heading of {state}
///
/// The heading itself, also of a state that takes stories only on its box.
Future<void> iHoldPlanningStoryOverTheHeadingOf(WidgetTester tester, String id, String state) =>
    holdPlanningStory(tester, id, state, heading: true);
