import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/drafts.dart';

/// Usage: there is no Drafts section
Future<void> thereIsNoDraftsSection(WidgetTester tester) async {
  await downTheTasksPage(tester, () {
    expect(
      find.byKey(const Key('task-drafts')),
      findsNothing,
      reason: 'a machine without drafts lists none, not an empty list',
    );
    expect(find.text('Drafts'), findsNothing);
  });
}
