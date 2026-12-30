import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/expand_list_rows.dart';

/// Usage: no machine notice says {'cannot be reached'}
Future<void> noMachineNoticeSays(WidgetTester tester, String words) async {
  await expandListRows(tester);
  expect(
    find.descendant(
      of: find.byKey(const Key('open-attention')),
      matching: find.descendant(
        of: find.byWidgetPredicate((widget) => '${widget.key}'.contains("'machine-notice ")),
        matching: find.textContaining(words, findRichText: true),
      ),
    ),
    findsNothing,
  );
}
