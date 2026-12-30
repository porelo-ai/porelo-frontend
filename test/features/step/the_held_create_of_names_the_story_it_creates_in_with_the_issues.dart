import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/held_saves.dart';

/// Usage: the held create of {'A faster board'} names the story it creates in {'checkout'} with the issues {'Read in parallel; Cache the pages'}
Future<void> theHeldCreateOfNamesTheStoryItCreatesInWithTheIssues(
  WidgetTester tester,
  String title,
  String repository,
  String issues,
) async {
  final save = heldSaveId(title);
  final command = '$save/0';
  expect(tester.widget<Text>(find.byKey(Key('held-save-title $save'))).data, 'New story: $title');
  expect(
    tester.widget<Text>(find.byKey(Key('held-save-creates $command'))).data,
    'Creates the story "$title" in $repository.',
  );
  expect(tester.widget<Text>(find.byKey(Key('held-save-creates-issues $command'))).data, 'With the issues: $issues.');
  expect(
    tester.widget<Text>(find.byKey(Key('held-save-creates-unknown $command'))).data,
    'Whether the last try created it is not known.',
  );
}
