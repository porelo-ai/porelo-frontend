import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/src/app/lima_setup.dart' show limaVmName;

import '../support/e2e.dart';
import '../support/lima_run.dart';
import '../support/story_play.dart';

/// Usage: every check of that VM passed and I watch it
///
/// Whether a task's network is shut off stands there too, as not known: Porelo tells it only once a task's image is built.
Future<void> everyCheckOfThatVmPassedAndIWatchIt(WidgetTester tester) =>
    played(tester, 'lima-checks The first connection to it', () async {
      final checks = find.byWidgetPredicate(
        (widget) => switch (widget) {
          SelectableText(key: ValueKey<String>(:final value)) => value.startsWith('install-check '),
          _ => false,
        },
      );
      final words = tester.widgetList<SelectableText>(checks).map((each) => each.data).toList();
      // Porelo, its vault, the agent chosen, and the network.
      expect(words, hasLength(4));
      for (var index = 0; index < words.length; index++) {
        final row = find.ancestor(of: checks.at(index), matching: find.byType(Row)).first;
        final mark = tester.widget<Icon>(find.descendant(of: row, matching: find.byType(Icon)).first);
        final network = words[index]!.startsWith('Whether a task’s network is shut off');
        expect(mark.icon, network ? Icons.radio_button_unchecked : Icons.check_circle_outline, reason: words[index]);
      }
      await press(tester, find.byKey(const Key('install-open')));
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
