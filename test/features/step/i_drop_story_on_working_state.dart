import 'package:flutter_test/flutter_test.dart';

import 'i_drop_the_planning_story.dart';
import 'i_hold_planning_story_over.dart';

/// Usage: I drop story {story} on working state {state}
Future<void> iDropStoryOnWorkingState(WidgetTester tester, String story, String state) async {
  await holdPlanningStory(tester, story, state);
  await iDropThePlanningStory(tester);
}
