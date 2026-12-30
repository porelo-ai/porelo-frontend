import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: I stop following
Future<void> iStopFollowing(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('follow')));
  await World.settle(tester);
}
