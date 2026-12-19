import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: another run of {id} started on the machine unseen
///
/// The planner holds another run than the one this window shows; no event has told the window yet.
Future<void> anotherRunOfStartedOnTheMachineUnseen(WidgetTester tester, String story) async {
  World.planning.runElsewhere('checkout', story);
}
