import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: I ask to run the tests of the waiting push
Future<void> iAskToRunTheTestsOfTheWaitingPush(WidgetTester tester) async {
  final button = find.byKey(const Key('review-try'));
  await tester.ensureVisible(button);
  await World.settle(tester);
  await tester.tap(button);
  await World.settle(tester);
}
