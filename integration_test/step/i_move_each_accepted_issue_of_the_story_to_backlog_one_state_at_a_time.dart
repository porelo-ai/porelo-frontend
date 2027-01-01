import 'package:flutter_test/flutter_test.dart';

import '../support/idea_walk.dart';

/// Usage: I move each accepted issue of the story to Backlog one state at a time
Future<void> iMoveEachAcceptedIssueOfTheStoryToBacklogOneStateAtATime(WidgetTester tester) =>
    walked(tester, '4 the person moves each accepted issue to Backlog, one state at a time', () async {
      await knowTheStory();
      await toTheStory(tester);
      // The states a person may move to, in the board's order: every one between Accepted and Backlog is walked.
      final offered = await theMovesOffered(tester, Walk.issues.first.id);
      expect(offered, containsAllInOrder(['Analyzed', 'Estimated', 'Backlog']), reason: 'the move menu of an issue');
      final to = offered.indexOf('Backlog');
      const before = {Walk.newState, Walk.preAnalysis, Walk.accepted};
      for (final state in offered.sublist(0, to + 1).where((each) => !before.contains(each))) {
        for (final issue in Walk.issues) {
          // A run taken up again finds an issue the window already moved on.
          if (await probeHolds(['issue-state', issue.id, state])) continue;
          await moveAndSave(tester, issue.id, state);
          await theIssueStandsIn(issue.id, state);
          noteStep('   ${issue.id} moved to $state and read there');
        }
        await probe(['story-state', Walk.story!, state]);
      }
    });
