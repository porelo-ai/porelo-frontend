import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: I follow its log again
Future<void> iFollowItsLogAgain(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('running-follow-log')));
  await World.settle(tester);
}
