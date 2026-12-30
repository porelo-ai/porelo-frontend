import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: I agree to remove it
Future<void> iAgreeToRemoveIt(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('remove-what-was-built')));
  await World.settle(tester);
}
