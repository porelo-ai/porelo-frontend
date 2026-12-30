import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: I restore from it
Future<void> iRestoreFromIt(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('restore-it')));
  await World.settle(tester);
}
