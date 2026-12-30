import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: I call it {'schema-work'}
Future<void> iCallIt(WidgetTester tester, String name) async {
  await World.toStartStep(tester, StartPage.task);
  await tester.enterText(find.byKey(const Key('start-name')), name);
  await World.settle(tester);
}
