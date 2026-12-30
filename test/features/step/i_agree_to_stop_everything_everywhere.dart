import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: I agree to stop everything everywhere
Future<void> iAgreeToStopEverythingEverywhere(WidgetTester tester) async {
  // A second, separate act. The first press only asks.
  await tester.tap(find.byKey(const Key('stop-everywhere-now')));
  await World.settle(tester);
}
