import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: I refresh every machine
Future<void> iRefreshEveryMachine(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('refresh-all')));
  await World.settle(tester);
}
