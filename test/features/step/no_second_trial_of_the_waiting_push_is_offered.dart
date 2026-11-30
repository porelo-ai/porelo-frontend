import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Usage: no second trial of the waiting push is offered
Future<void> noSecondTrialOfTheWaitingPushIsOffered(WidgetTester tester) async {
  expect(tester.widget<IconButton>(find.byKey(const Key('review-try'))).onPressed, isNull);
}
