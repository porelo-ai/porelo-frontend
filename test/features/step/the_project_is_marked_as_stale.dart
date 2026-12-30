import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/tiles.dart';

/// Usage: the project {'billing'} is marked as stale
Future<void> theProjectIsMarkedAsStale(WidgetTester tester, String project) async {
  await lookingAtTheProjects(tester, () async {
    expect(find.descendant(of: cardFor(project), matching: find.byKey(const Key('project-stale'))), findsOneWidget);
  });
}
