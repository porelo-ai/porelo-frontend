import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xterm/xterm.dart';

import '../support/e2e.dart';
import '../support/idea_walk.dart';
import '../support/story_play.dart';

/// Usage: I work in that work by hand from the interface
Future<void> iWorkInThatWorkByHandFromTheInterface(WidgetTester tester) =>
    played(tester, '5 the person works in the work by hand from the window', () async {
      final container = Played.container ?? fail('no work was started');
      // The window hears of work started on the machine a moment later than the machine lists it.
      await toThePlace(tester, 'work');
      final listed = find.byKey(ValueKey<String>('tile-menu $container'));
      final by = DateTime.now().add(const Duration(seconds: 30));
      while (listed.evaluate().isEmpty && DateTime.now().isBefore(by)) {
        await pumpFor(tester);
      }
      await chooseFromTheMenuOfTheTile(tester, container, 'Work in it by hand');
      // Work started away from the window never had a terminal, and the window opens one only when asked.
      final open = find.text('Open a new terminal');
      await pumpUntil(
        tester,
        () => open.evaluate().isNotEmpty || find.byType(TerminalView).evaluate().isNotEmpty,
        timeout: const Duration(minutes: 1),
        what: 'the terminal of $container, or the offer to open one',
      );
      if (open.evaluate().isNotEmpty) await tester.tap(open);
      Played.ofTheWork = await theSessionsTerminal(tester);
      // Ready once the stub says so in its session, read on the machine: what is typed before goes to nobody.
      var shown = <String>[];
      await until(
        tester,
        () async {
          try {
            shown = await theSessionOfTheWork();
          } on StateError {
            return false;
          }
          return shown.any((line) => line.contains('stub: at work, nothing asked'));
        },
        within: const Duration(minutes: 5),
        asked: () =>
            'asked for the stub waiting for input in the session of $container; it showed ${shown.join(' / ')}',
      );
    });
