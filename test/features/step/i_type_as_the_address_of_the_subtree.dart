import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: I type {'https://example.org/lib.git'} as the address of the subtree {'vendor/lib'}
Future<void> iTypeAsTheAddressOfTheSubtree(WidgetTester tester, String address, String directory) async {
  final field = find.byKey(ValueKey<String>('subtree-address $directory'));
  await tester.ensureVisible(field);
  await tester.enterText(field, address);
  await World.settle(tester);
}
