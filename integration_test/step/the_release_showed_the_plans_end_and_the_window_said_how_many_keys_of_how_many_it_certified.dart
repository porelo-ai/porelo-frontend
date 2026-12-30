import 'package:flutter_test/flutter_test.dart';

import 'package:material_ui/material_ui.dart';

import '../support/e2e.dart';
import '../support/each_machine.dart';

/// Usage: the release showed the plan's end and the window said how many keys of how many it certified
///
/// The plan's end is the one Start work's wizard showed or took; the keys certified for it are said in the story's
/// work, which this step opens and leaves open for its picture.
Future<void> theReleaseShowedThePlansEndAndTheWindowSaidHowManyKeysOfHowManyItCertified(WidgetTester tester) =>
    eachStep(
      tester,
      7,
      "the release showed the plan's end and the window said how many keys of how many it certified",
      picture: true,
      () async {
        expect(EachMachine.found['until'], matches(RegExp(r'^\d{4}-\d{2}-\d{2} \d{2}:\d{2}$')));
        final story = theStoryOf(EachMachine.hostProject);
        await reachThePlanningOf(tester, EachMachine.host);
        await reachTheProject(tester, EachMachine.hostProject);
        await reachTheStory(tester, story);
        // The progress, 'Made <done> of <count> keys', may pass between two looks; what was made stays.
        final certified = find.byKey(const ValueKey<String>('plan-keys-certified'));
        final waiting = find.byKey(const ValueKey<String>('plan-keys-waiting'));
        if (!EachMachine.releasedHere) {
          // A window started again after a hold did not release the plan, and a release at the time of the hold may
          // have left the plan waiting: the person presses Certify more, as the page offers. Where this window made
          // the release, nothing is pressed: that the release itself certified the keys is what the line proves.
          // What a release certified is said only in the window that released: a plan the release left waiting is
          // seen here within the read of its work, and one it certified shows nothing this window can count.
          final by = DateTime.now().add(const Duration(seconds: 30));
          while (waiting.evaluate().isEmpty && DateTime.now().isBefore(by)) {
            await pumpFor(tester);
          }
          final more = find.byKey(const ValueKey<String>('plan-keys-more'), skipOffstage: false);
          if (waiting.evaluate().isEmpty || more.evaluate().isEmpty) {
            fail(
              'the plan does not wait, and what its release certified is said only in the window that released it: '
              'this line holds only in a run that played line 6 in the same window; release a fresh plan',
            );
          }
          await certifyMoreKeys(tester, more);
        }
        // The plan waits until its keys are made, and the next read of its work says so.
        await pumpUntil(
          tester,
          () => certified.evaluate().isNotEmpty && waiting.evaluate().isEmpty,
          what: 'the keys certified and the plan no longer waiting',
          timeout: const Duration(minutes: 3),
        );
        expect(
          tester.widget<Text>(certified.first).data,
          matches(RegExp(r'^Made \d+ keys?; the stock held \d+ then$')),
        );
        expect(find.byKey(const ValueKey<String>('plan-keys-refusal')), findsNothing);
        expect(find.byKey(const ValueKey<String>('plan-keys-waiting')), findsNothing);
      },
    );
