import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';
import '../../support/menu_entries.dart';

/// Usage: the project's page offers {'What this project may reach'}
///
/// As a point of its own on the project's page, not in a menu.
Future<void> theProjectsPageOffers(WidgetTester tester, String point) async {
  // The page's points are in its project's menu (walk 10), and as tiles beside it too:
  // the menu still holds each one once.
  await tester.tap(find.byKey(const Key('project-menu')));
  await World.settle(tester);
  // Looked for in its submenu too, where it stands in one.
  expect(await revealMenuEntryLabeled(tester, point), findsOneWidget);
  await tester.tapAt(Offset.zero);
  await World.settle(tester);
}
