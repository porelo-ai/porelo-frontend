import 'package:flutter_test/flutter_test.dart';

import '../support/held_saves.dart';
import '../support/world.dart';

/// Usage: the planner holds a create of the issue {'Round the cart total'} in {'payments-api'}
///
/// A new issue made in a window, whose one try the tracker did not confirm: whether it stands is not known.
Future<void> thePlannerHoldsACreateOfTheIssueIn(WidgetTester tester, String title, String repository) async {
  World.planning.holdSave('checkout', heldCreateOf(title, repository: repository), as: title);
  await World.settle(tester);
}
