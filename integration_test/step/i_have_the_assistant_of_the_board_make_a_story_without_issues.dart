import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/e2e.dart';
import '../support/idea_walk.dart';

/// Usage: I have the assistant of the board make a story without issues
Future<void> iHaveTheAssistantOfTheBoardMakeAStoryWithoutIssues(WidgetTester tester) =>
    walked(tester, '2 the person has the assistant of the board make a story without issues', () async {
      // The board has no form for a new story; its assistant makes one for the person.
      final assistant = find.byKey(const Key('planning-start-assistant'));
      await pumpUntil(
        tester,
        () => assistant.evaluate().isNotEmpty && tester.widget<IconButton>(assistant).onPressed != null,
        timeout: const Duration(minutes: 1),
        what: 'Start Assistant offered on the board',
      );
      await tester.ensureVisible(assistant);
      await tester.tap(assistant);
      await pumpUntil(
        tester,
        () =>
            find.byKey(const Key('assistant-words')).evaluate().isNotEmpty ||
            find.byKey(const Key('assistant-copy-lines')).evaluate().isNotEmpty,
        timeout: const Duration(minutes: 1),
        what: 'the dialog of Start assistant',
      );
      await startTheAssistant(tester, words: Walk.storyWords);
      await toThePlace(tester, 'planning');
      final terminal = await openTheAssistantsTerminal(
        tester,
        find.byKey(const Key('assistant-start-open')),
        'the board to offer the terminal of the assistant',
      );
      await talkUntil(
        tester,
        terminal,
        () => probeHolds(['story-id', Walk.title]),
        answers: ['I agree with the story exactly as written. Make it now, without any issue, then say so.'],
        what: 'the planner to hold a story titled ${Walk.title}',
      );
      await endTheAssistant(tester, terminal);
    });
