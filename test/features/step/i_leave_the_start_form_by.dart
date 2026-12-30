import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/src/ui/start_work_view.dart';

import '../support/world.dart';

/// Usage: I leave the start form by {'Escape'}
///
/// `Escape`, `the barrier` (a press outside the form) or `Leave`.
Future<void> iLeaveTheStartFormBy(WidgetTester tester, String how) async {
  switch (how) {
    case 'Escape':
      // From inside the form, where a person's keyboard is.
      await World.toStartStep(tester, StartPage.task);
      await tester.tap(find.byKey(const Key('start-name')));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    case 'the barrier':
      await tester.tapAt(const Offset(4, 4));
    default:
      await World.toItsLeaving(tester);
      await tester.tap(find.byKey(const Key('wizard-leave')));
  }
  await World.settle(tester);
  await World.confirmLeaving(tester);
  expect(find.byType(StartWorkDialog), findsNothing, reason: 'the form must be gone');
}
