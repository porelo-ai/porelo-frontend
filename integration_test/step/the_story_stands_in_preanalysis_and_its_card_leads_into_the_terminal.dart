import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/e2e.dart';
import '../support/idea_walk.dart';

/// Usage: the story stands in Pre-Analysis and its card leads into the terminal
Future<void> theStoryStandsInPreanalysisAndItsCardLeadsIntoTheTerminal(WidgetTester tester) =>
    walked(tester, '3 read: the story stands in ${Walk.preAnalysis}, its card leads into the terminal', () async {
      await probe(['story-state', Walk.story!, Walk.preAnalysis]);
      await theCardOnTheBoard(tester);
      await pumpUntil(
        tester,
        () => find.byKey(Key('planning-pre-analysis-terminal ${Walk.story}')).evaluate().isNotEmpty,
        timeout: const Duration(minutes: 5),
        what: 'the card of ${Walk.story} to lead into the terminal of its assistant',
      );
    });
