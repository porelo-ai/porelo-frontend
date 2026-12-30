import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: I merge the change {'plan'} signed
Future<void> iMergeTheChangeSigned(WidgetTester tester, String name) async {
  await tester.ensureVisible(find.byKey(ValueKey<String>('merge-change $name')));
  await tester.tap(find.byKey(ValueKey<String>('merge-change $name')));
  await World.settle(tester);
}
