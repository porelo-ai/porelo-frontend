import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: the repository {'billing'} cannot be started from its row
Future<void> theRepositoryCannotBeStartedFromItsRow(WidgetTester tester, String repository) async {
  await World.showRepository(tester, repository);
  final row = find.byKey(Key('repository $repository'));
  expect(row, findsOneWidget);
  final tile = find.descendant(of: row, matching: find.byType(ListTile), matchRoot: true);
  expect(tester.widget<ListTile>(tile).onTap, isNull, reason: 'a tap on $repository starts work there');
}
