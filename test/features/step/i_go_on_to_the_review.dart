import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: I go on to the review
Future<void> iGoOnToTheReview(WidgetTester tester) async {
  await World.toStartStep(tester, StartPage.review);
  expect(find.byKey(const Key('start-go')), findsOneWidget);
}
