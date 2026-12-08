import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_planning/src/planning.dart';

import '../support/world.dart';

/// Usage: the planner holds the discussion's Start because {'the Porelo-Vault is locked'}
///
/// Porelo cannot start the discussion now, so the planner answers its start as waiting and asks again by itself:
/// `the Porelo-Vault is locked` or `Porelo holds the starts`.
Future<void> thePlannerHoldsTheDiscussionsStartBecause(WidgetTester tester, String cause) async {
  World.planning.discussionWaits = switch (cause) {
    'the Porelo-Vault is locked' => PlanningStartWait.vaultLocked,
    'Porelo holds the starts' => PlanningStartWait.startsHeld,
    _ => fail('no such hold: $cause'),
  };
}
