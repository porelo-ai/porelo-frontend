import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/src/ui/told_parts.dart';

/// Usage: it says as an error {words}
Future<void> itSaysAsAnError(WidgetTester tester, String words) async {
  final outcome = find.byKey(const Key('held-message-outcome'));
  expect(outcome, findsOneWidget);
  final said = tester.widget<Text>(outcome);
  final warning = find.ancestor(of: outcome, matching: find.byType(ToldWarning));
  expect(warning, findsOneWidget, reason: 'a refused delivery must stay visibly failed');
  final title = tester.widget<ToldWarning>(warning).title;
  expect('$title. ${said.data}', words);
  expect(
    find.byKey(const Key('release-message')),
    findsNothing,
    reason: 'a failed delivery must not imply a retry was sent',
  );
}
