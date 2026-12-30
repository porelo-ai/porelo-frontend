import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: I choose the forge {'github.com'}
Future<void> iChooseTheForge(WidgetTester tester, String host) async {
  // A card on the Forges page now (walk 10).
  await tester.tap(find.byKey(ValueKey<String>('forge $host')));
  await World.settle(tester);
}
