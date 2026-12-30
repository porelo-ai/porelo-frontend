import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: I start work in default on the one called {'tools'}
Future<void> iStartWorkInDefaultOnTheOneCalled(WidgetTester tester, String name) async {
  await World.toStartStep(tester, StartPage.repository);
  await World.tapInView(tester, 'start-way before');
  await World.tapInView(tester, 'default-repository $name');
  await tester.tap(find.byKey(const Key('wizard-next')));
  await World.settle(tester);
}
