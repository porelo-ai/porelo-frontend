import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: I forget the address of the subtree {'vendor/lib'}
Future<void> iForgetTheAddressOfTheSubtree(WidgetTester tester, String directory) async {
  final button = find.byKey(ValueKey<String>('subtree-forget $directory'));
  await tester.ensureVisible(button);
  await tester.tap(button);
  await World.settle(tester);
}
