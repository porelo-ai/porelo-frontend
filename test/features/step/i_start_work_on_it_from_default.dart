import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: I start work on it from default
Future<void> iStartWorkOnItFromDefault(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('wizard-next')));
  await World.settle(tester);
}
