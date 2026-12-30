import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: I name the user {'me'}
Future<void> iNameTheUser(WidgetTester tester, String name) async {
  await tester.enterText(find.byKey(const Key('connection-account')), name);
  await World.settle(tester);
}
