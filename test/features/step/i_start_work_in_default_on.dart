import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: I start work in default on {'git@example.org:acme/tools.git'}
Future<void> iStartWorkInDefaultOn(WidgetTester tester, String address) async {
  await World.toStartStep(tester, StartPage.repository);
  await World.tapInView(tester, 'start-way address');
  await tester.enterText(find.byKey(const Key('default-address')), address);
  await World.settle(tester);
  await tester.tap(find.byKey(const Key('wizard-next')));
  await World.settle(tester);
}
