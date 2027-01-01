import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/idea_walk.dart';

/// Usage: I agree to the first issues of the story in that terminal
Future<void> iAgreeToTheFirstIssuesOfTheStoryInThatTerminal(WidgetTester tester) =>
    walked(tester, '3 the person agrees to the first issues in the terminal', () async {
      await theCardOnTheBoard(tester);
      final terminal = await openTheAssistantsTerminal(
        tester,
        find.byKey(Key('planning-pre-analysis-terminal ${Walk.story}')),
        'the card of ${Walk.story} to lead into the terminal of its assistant',
      );
      // No issue is made before the person's yes, which is given once the assistant proposed some and waits.
      await untilQuiet(tester, terminal, quiet: const Duration(minutes: 1), within: Walk.taskDeadline);
      expect(await theStorysIssues(Walk.story!), isEmpty, reason: 'the assistant waits for the yes');
      await say(tester, terminal, Walk.issueWords);
      await talkUntil(
        tester,
        terminal,
        () async =>
            await probeHolds(['issues', Walk.story!]) &&
            (await theStorysIssues(Walk.story!)).length >= Walk.issueRepositories.length,
        answers: ['Yes, make the issues now exactly as I named them, then say so.'],
        what: 'the planner to hold the first issues of ${Walk.story}',
      );
      await endTheAssistant(tester, terminal);
    });
