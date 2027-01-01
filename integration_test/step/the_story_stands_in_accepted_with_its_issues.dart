import 'package:flutter_test/flutter_test.dart';

import '../support/idea_walk.dart';

/// Usage: the story stands in Accepted with its issues
Future<void> theStoryStandsInAcceptedWithItsIssues(WidgetTester tester) =>
    walked(tester, '3 read: the story stands in ${Walk.accepted} with its issues', () async {
      final issues = Walk.issues = await theStorysIssues(Walk.story!);
      // One issue in each repository, as the later steps start one builder for each.
      expect([for (final issue in issues) issue.repository], unorderedEquals(Walk.issueRepositories));
      for (final issue in issues) {
        await theIssueStandsIn(issue.id, Walk.accepted);
      }
      await probe(['story-state', Walk.story!, Walk.accepted]);
    });
