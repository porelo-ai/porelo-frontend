import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: I try to open the plans
Future<void> iTryToOpenThePlans(WidgetTester tester) async {
  await tester.ensureVisible(World.plansRow());
  await tester.tap(World.plansRow());
  await World.settle(tester);
}
