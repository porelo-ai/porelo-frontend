import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: I grant it
Future<void> iGrantIt(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('widen-apply')));
  await World.settle(tester);
}
