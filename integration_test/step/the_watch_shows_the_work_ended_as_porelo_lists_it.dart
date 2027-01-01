import 'package:flutter_test/flutter_test.dart';

import '../support/story_play.dart';

/// Usage: the watch shows the work ended as porelo lists it
Future<void> theWatchShowsTheWorkEndedAsPoreloListsIt(WidgetTester tester) => played(
  tester,
  '15 the watch shows the work ended, as porelo task list prints it',
  () async {
    // Its agent ended while the work still stands, or the work was stopped.
    try {
      await untilTheWatchShowsTheRow(
        tester,
        wanted: (row) => const {'ended', 'done'}.contains(row.activity) || !row.state.startsWith('Up'),
      );
    } catch (_) {
      await printWhatBecameOfTheAgent();
      rethrow;
    }
  },
  leansOn: 'watch',
  goesOn: true,
);
