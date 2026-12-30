import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: starting is offered
Future<void> startingIsOffered(WidgetTester tester) async {
  await World.toStartStep(tester, StartPage.review);
  expect(tester.widget<FilledButton>(find.byKey(const Key('start-go'))).onPressed, isNotNull);
}
