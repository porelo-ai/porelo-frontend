import 'package:flutter_test/flutter_test.dart';

import '../support/held_saves.dart';
import '../support/world.dart';

/// Usage: Needs you holds the held saves of {'checkout'}
Future<void> needsYouHoldsTheHeldSavesOf(WidgetTester tester, String project) async {
  expect(heldSavesInNeedsYou(project), findsOneWidget);
  // The title says how many are held and which machine's planner holds them.
  expect(
    find.textContaining(
      RegExp('^Held saves \\(\\d+\\) · ${RegExp.escape(project)} on ${RegExp.escape(World.machines.current.name)}\$'),
    ),
    findsOneWidget,
  );
}
