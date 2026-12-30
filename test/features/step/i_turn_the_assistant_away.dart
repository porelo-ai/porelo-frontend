import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: I turn the assistant away
Future<void> iTurnTheAssistantAway(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('wizard-leave')));
  await World.settle(tester);
  await tester.tap(find.byKey(const Key('wizard-confirm leave')));
  await World.settle(tester);
}
