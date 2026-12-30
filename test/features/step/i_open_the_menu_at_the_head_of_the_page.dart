import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: I open the menu at the head of the page
Future<void> iOpenTheMenuAtTheHeadOfThePage(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('project-menu')));
  await World.settle(tester);
}
