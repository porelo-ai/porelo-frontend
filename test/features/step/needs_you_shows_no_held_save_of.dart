import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/held_saves.dart';

/// Usage: Needs you shows no held save of {story}
Future<void> needsYouShowsNoHeldSaveOf(WidgetTester tester, String story) async {
  expect(find.byKey(const Key('open-attention')), findsOneWidget);
  // A held move kept under Needs you once it was resent or dropped makes this fail.
  expect(find.byKey(Key('held-save ${heldSaveId(story)}')), findsNothing);
}
