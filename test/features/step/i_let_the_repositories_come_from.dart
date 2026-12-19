import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/ui/start_parts.dart';

import '../support/world.dart';

/// Usage: I let the repositories come from {'From my forges'}
Future<void> iLetTheRepositoriesComeFrom(WidgetTester tester, String way) async {
  await tester.tap(find.descendant(of: find.byType(StartTabs), matching: find.text(way)));
  await World.settle(tester);
}
