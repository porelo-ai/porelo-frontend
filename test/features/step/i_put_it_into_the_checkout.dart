import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: I put it into the checkout
Future<void> iPutItIntoTheCheckout(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('review-forward')));
  await World.settle(tester);
  expect(find.byType(TextField), findsNothing);
  await tester.tap(find.text('Put it there'));
  await World.settle(tester);
}
