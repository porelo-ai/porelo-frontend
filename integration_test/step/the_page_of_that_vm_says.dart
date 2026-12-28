import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/lima_run.dart';
import '../support/story_play.dart';

/// Usage: the page of that VM says {'Porelo does not run in it'}
Future<void> thePageOfThatVmSays(WidgetTester tester, String words) =>
    played(tester, 'lima-says The page says "$words"', () async {
      String said() => [
        for (final key in const ['machine-signal-title', 'machine-signal-words'])
          for (final each in find.byKey(Key(key)).evaluate()) (each.widget as Text).data ?? '',
      ].join(': ');
      await untilBy(
        tester,
        soon(const Duration(minutes: 3)),
        () => said().contains(words),
        asked: () => '"$words" on the page; it says "${said()}"',
      );
    });
