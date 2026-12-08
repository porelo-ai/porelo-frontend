import 'package:flutter_test/flutter_test.dart';

import 'package:flutter/material.dart';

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
        final card = find.byKey(ValueKey<String>('planning-story $story'));
        await tester.ensureVisible(card.first);
        await pumpFor(tester);
        await tester.tap(card.first);
        // The progress, 'Made <done> of <count> keys', may pass between two looks; what was made stays.
        final certified = find.byKey(const ValueKey<String>('plan-keys-certified'));
        final waiting = find.byKey(const ValueKey<String>('plan-keys-waiting'));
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
