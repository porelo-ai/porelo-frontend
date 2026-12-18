import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: logging in is not offered
Future<void> loggingInIsNotOffered(WidgetTester tester) async {
  await World.toStartStep(tester, StartPage.task);
  expect(find.byKey(const Key('start-agent')), findsOneWidget, reason: 'the step that would offer it');
  expect(find.byKey(const Key('log-in-with-the-agent')), findsNothing);
}
