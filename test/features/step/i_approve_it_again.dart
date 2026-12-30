import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: I approve it again
Future<void> iApproveItAgain(WidgetTester tester) async {
  final again = find.byKey(const Key('review-approve-again'));
  await tester.ensureVisible(again);
  await tester.pump();
  await tester.tap(again);
  await World.settle(tester);
}
