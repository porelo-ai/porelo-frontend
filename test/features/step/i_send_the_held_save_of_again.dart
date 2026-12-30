import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/held_saves.dart';
import '../support/world.dart';

/// Usage: I send the held save of {'Round the cart total'} again
Future<void> iSendTheHeldSaveOfAgain(WidgetTester tester, String title) async {
  await tester.tap(find.byKey(Key('held-save-resend-confirm ${heldSaveId(title)}')));
  await World.settle(tester);
}
