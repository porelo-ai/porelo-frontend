import 'package:flutter_test/flutter_test.dart';

import 'package:flutter/widgets.dart';

import '../support/e2e.dart';
import '../support/each_machine.dart';

/// Usage: I press Start work and close the window while the laptop stops
///
/// The release's order is Start work's: the planner starts the plan's tasks itself once its keys stand. Once the story
/// works, the driver is asked to stop the laptop, which closes the window; this run of the walk ends here.
///
/// In a window started again after a hold, where line 6 was not played, an issue of the plan that waits for a person
/// because it was offered while the stock was empty is certified as a person does. Work that is already done cannot
/// be rebuilt, since the laptop's stop must find the plan's authors running: it fails at once, saying a fresh release
/// is needed.
Future<void> iPressStartWorkAndCloseTheWindowWhileTheLaptopStops(WidgetTester tester) =>
    eachStep(tester, 8, 'I press Start work and close the window while the laptop stops', () async {
      final story = theStoryOf(EachMachine.hostProject);
      await reachThePlanningOf(tester, EachMachine.host);
      await reachTheProject(tester, EachMachine.hostProject);
      await reachTheStory(tester, story);
      var certifiedHere = false;
      if (!EachMachine.releasedHere) {
        final more = find.byKey(const ValueKey<String>('plan-certify-more'), skipOffstage: false);
        // The issues are read after the page opens: a look of up to 20 seconds for an issue that waits.
        final by = DateTime.now().add(const Duration(seconds: 20));
        while (more.evaluate().isEmpty && DateTime.now().isBefore(by)) {
          await pumpFor(tester);
        }
        if (more.evaluate().isNotEmpty) {
          await certifyMoreKeys(tester, more);
          certifiedHere = true;
        }
      }
      // Back from the story's work to the board, whose card says the story works.
      await reachTheBoard(tester);
      final review = find.byKey(ValueKey<String>('planning-card-badge $story review'));
      await pumpUntil(
        tester,
        () {
          // Work that waits for a person shows as review too: only where nothing was certified here is it work ended.
          if (!EachMachine.releasedHere && !certifiedHere && !theStoryWorks(story) && review.evaluate().isNotEmpty) {
            fail(
              'the story $story shows work waiting for review and none working: the plan\'s tasks ended already, '
              'and the laptop\'s stop needs its authors running; release a fresh plan and walk again from line 6',
            );
          }
          return theStoryWorks(story);
        },
        what: 'the story $story working',
        timeout: const Duration(minutes: 10),
      );
      await askTheDriver('stop-laptop', waits: false);
    });
