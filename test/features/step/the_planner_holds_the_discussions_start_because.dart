import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_planner/planner.dart' show StartedTaskWaitsOn;

import '../support/world.dart';

/// Usage: the planner holds the discussion's Start because {'the Porelo-Vault is locked'}
///
/// Porelo cannot start the discussion now, so the planner answers its start as waiting and asks again by itself:
/// `the Porelo-Vault is locked`, `Porelo holds the starts` or `this machine offers no gate`.
Future<void> thePlannerHoldsTheDiscussionsStartBecause(WidgetTester tester, String cause) async {
  World.planning.discussionWaits = switch (cause) {
    'the Porelo-Vault is locked' => StartedTaskWaitsOn.vaultLocked,
    'Porelo holds the starts' => StartedTaskWaitsOn.startsHeld,
    'this machine offers no gate' => StartedTaskWaitsOn.functionNotOffered,
    _ => fail('no such hold: $cause'),
  };
}
