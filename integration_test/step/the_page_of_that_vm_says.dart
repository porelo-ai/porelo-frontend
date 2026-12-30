import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/lima_run.dart';
import '../support/story_play.dart';

/// Usage: the page of that VM says {'Porelo does not run in it'}
Future<void> thePageOfThatVmSays(WidgetTester tester, String words) =>
    played(tester, 'lima-says The page says "$words"', () async {
      final signal = find.byKey(const Key('machine-signal-words'));
      String said() => signal.evaluate().map((each) => (each.widget as Text).data).nonNulls.join(' ');
      await untilBy(
        tester,
        soon(const Duration(minutes: 3)),
        () => said().contains(words),
        asked: () => '"$words" on the page; it says "${said()}"',
      );
    });
