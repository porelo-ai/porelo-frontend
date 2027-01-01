import 'package:flutter_test/flutter_test.dart';

import '../support/idea_walk.dart';

/// Usage: the planner holds the story without issues in Idea
Future<void> thePlannerHoldsTheStoryWithoutIssuesInIdea(WidgetTester tester) =>
    walked(tester, '2 read: the planner holds the story without issues in ${Walk.newState}', () async {
      final story = Walk.story = (await probe(['story-id', Walk.title])).trim();
      await probe(['story-state', story, Walk.newState]);
      expect(await theStorysIssues(story), isEmpty, reason: '$story has no issue yet');
      await probe(['events', '20']);
    });
