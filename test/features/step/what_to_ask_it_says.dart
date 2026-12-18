import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: what to ask it says {'Fix the rounding in Money.pennies'}
Future<void> whatToAskItSays(WidgetTester tester, String words) async {
  await World.toStartStep(tester, StartPage.task);
  final box = tester.widget<TextField>(find.byKey(const Key('start-prompt')));
  expect(box.controller?.text, contains(words));
}
