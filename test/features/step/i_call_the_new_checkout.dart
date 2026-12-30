import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: I call the new checkout {'mine'}
Future<void> iCallTheNewCheckout(WidgetTester tester, String name) async {
  await tester.ensureVisible(find.byKey(const Key('start-checkout-name')));
  await tester.enterText(find.byKey(const Key('start-checkout-name')), name);
  await World.settle(tester);
}
