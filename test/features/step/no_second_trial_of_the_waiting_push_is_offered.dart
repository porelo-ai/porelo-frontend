import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Usage: no second trial of the waiting push is offered
Future<void> noSecondTrialOfTheWaitingPushIsOffered(WidgetTester tester) async {
  expect(tester.widget<IconButton>(find.byKey(const Key('review-try'))).onPressed, isNull);
}
