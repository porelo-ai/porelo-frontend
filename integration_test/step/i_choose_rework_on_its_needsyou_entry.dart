import 'package:flutter_test/flutter_test.dart';

import '../support/idea_walk.dart';
import '../support/planner_moves.dart';
import '../support/reworks.dart';

/// Usage: I choose Rework on its Needs-you entry
Future<void> iChooseReworkOnItsNeedsyouEntry(WidgetTester tester) =>
    walked(tester, "11 [needs-you-offer] the person chooses Rework on the second's Needs-you entry", () async {
      final second = theSecondIssue();
      // Taken up again after Rework was sent: the planner's run holds the rework, in its builder's task or a new one,
      // or its reading is no longer stopped, as the step before read it.
      final rework = await theReworkIn(second.repository);
      if (rework != null) {
        noteStep('   Rework was chosen already: the rework of ${second.id} runs in ${rework.task}');
        return;
      }
      if (await probeHolds(['attention', second.id, 'NONE'])) {
        noteStep('   Rework was chosen already: ${second.id} needs nobody');
        return;
      }
      await chooseRework(tester, second.id);
    });
