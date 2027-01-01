import 'package:flutter_test/flutter_test.dart';

import '../support/idea_walk.dart';
import '../support/results_land.dart';
import '../support/reworks.dart';

/// Usage: the window starts the offered rework task and it ends
Future<void> theWindowStartsTheOfferedReworkTaskAndItEnds(WidgetTester tester) =>
    walked(tester, '13 [findings] the window starts the offered rework task and it ends', () async {
      // The window starts the planner's follow-up order by itself, as it starts the readers: one rework per repository
      // of an issue whose reading stopped, with the reading's blocking findings, in its builder's task or a new one.
      final stopped = await theStoppedIssues();
      for (final issue in stopped) {
        await theReworksContainer(tester, issue.repository);
      }
      for (final issue in stopped) {
        await untilTheReworkEnds(tester, issue.id, issue.repository);
      }
    });
