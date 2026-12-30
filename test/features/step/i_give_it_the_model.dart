import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: I give it the model {'big-model'}
Future<void> iGiveItTheModel(WidgetTester tester, String model) async {
  await World.toStartStep(tester, StartPage.task);
  await tester.enterText(find.byKey(const Key('start-model')), model);
  await World.settle(tester);
}
