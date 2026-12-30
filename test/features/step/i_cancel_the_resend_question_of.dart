import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/held_saves.dart';
import '../support/world.dart';

/// Usage: I cancel the resend question of {'Round the cart total'}
Future<void> iCancelTheResendQuestionOf(WidgetTester tester, String title) async {
  await tester.tap(find.byKey(Key('held-save-resend-cancel ${heldSaveId(title)}')));
  await World.settle(tester);
}
