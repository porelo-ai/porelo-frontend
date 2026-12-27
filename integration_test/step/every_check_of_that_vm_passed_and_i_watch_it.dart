import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/lima_setup.dart' show LimaCheck, limaVmName;

import '../support/e2e.dart';
import '../support/lima_run.dart';
import '../support/story_play.dart';

/// Usage: every check of that VM passed and I watch it
///
/// Whether a task's network is shut off stands there too, as not known: Porelo tells it only once a task's image is built.
Future<void> everyCheckOfThatVmPassedAndIWatchIt(WidgetTester tester) =>
    played(tester, 'lima-checks The first connection to it', () async {
      for (final check in LimaCheck.values) {
        final said = find.byKey(Key('lima-finding ${check.name}'));
        expect(said, findsOneWidget, reason: '${check.title} is not said');
        final row = find.ancestor(of: said, matching: find.byType(Row)).first;
        final mark = tester.widget<Icon>(find.descendant(of: row, matching: find.byType(Icon)).first);
        expect(mark.icon, Icons.check_circle_outline, reason: tester.widget<SelectableText>(said).data);
      }
      await press(tester, find.byKey(const Key('setup-open')));
      final machines = await theMachines();
      await pumpUntil(
        tester,
        () => machines.all.any((each) => each.vm == limaVmName),
        timeout: const Duration(minutes: 1),
        what: 'the VM in the list of machines',
      );
      await untilTheVmAnswers(tester, const Duration(minutes: 2));
      LimaRun.watched = true;
    });
