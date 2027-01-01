import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/e2e.dart';
import '../support/idea_walk.dart';

/// Usage: I drop the story on Accept and start its assistant in the dialog
Future<void> iDropTheStoryOnAcceptAndStartItsAssistantInTheDialog(WidgetTester tester) =>
    walked(tester, '3 the person drops the story on Accept and starts its assistant', () async {
      // A run taken up again after the start finds the story there already, with its assistant kept.
      if (Walk.discussion != null && await probeHolds(['story-state', Walk.story!, Walk.preAnalysis])) {
        noteStep('   ${Walk.story} stands in ${Walk.preAnalysis} already');
        return;
      }
      await dragTheStoryTo(tester, Walk.accepted);
      await pumpUntil(
        tester,
        () =>
            find.byKey(const Key('assistant-words')).evaluate().isNotEmpty ||
            find.byKey(const Key('assistant-copy-lines')).evaluate().isNotEmpty,
        timeout: const Duration(minutes: 1),
        what: 'the dialog of Start assistant for ${Walk.story}',
      );
      // The drop alone moves nothing: Cancel would leave the story where it stood.
      await probe(['story-state', Walk.story!, Walk.newState]);
      final words = await startTheAssistant(tester);
      expect(words, contains(Walk.story!), reason: 'the words filled in name the story');
    });
