import 'package:flutter_test/flutter_test.dart';

import '../support/held_saves.dart';
import '../support/world.dart';

/// Usage: the planner holds a create of the story {'A faster board'} with the issues {'Read in parallel; Cache the pages'} in {'checkout'}
///
/// An idea taken up in a window: a new story with its new issues, whose one try the tracker did not confirm.
Future<void> thePlannerHoldsACreateOfTheStoryWithTheIssuesIn(
  WidgetTester tester,
  String title,
  String issues,
  String repository,
) async {
  World.planning.holdSave(
    'checkout',
    heldCreateOf(title, repository: repository, issues: issues.split('; ')),
    as: title,
  );
  await World.settle(tester);
}
