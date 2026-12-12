import 'package:flutter_test/flutter_test.dart';

import '../support/held_saves.dart';
import '../support/world.dart';

/// Usage: the planner holds a create of the issue {'Round the cart total'} in {'payments-api'} standing as {'payments-api#12'}
///
/// As above, and the board already holds one issue of that title in that repository, which the planner names.
Future<void> thePlannerHoldsACreateOfTheIssueInStandingAs(
  WidgetTester tester,
  String title,
  String repository,
  String standing,
) async {
  World.planning.holdSave(
    'checkout',
    heldCreateOf(title, repository: repository, standing: standing),
    as: title,
  );
  await World.settle(tester);
}
