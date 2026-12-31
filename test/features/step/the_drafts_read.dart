import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/drafts.dart';

/// Usage: the drafts read {'2, 1'}
///
/// The drafts' numbers as the page lists them, top to bottom.
Future<void> theDraftsRead(WidgetTester tester, String numbers) async {
  await toTheDrafts(tester);
  final rows = find.byWidgetPredicate(
    (widget) =>
        widget.key is ValueKey<String> && RegExp(r'^draft \d+$').hasMatch((widget.key! as ValueKey<String>).value),
  );
  final listed = rows.evaluate().toList()
    ..sort(
      (a, b) => tester.getTopLeft(find.byWidget(a.widget)).dy.compareTo(tester.getTopLeft(find.byWidget(b.widget)).dy),
    );
  expect(
    listed.map((row) => (row.widget.key! as ValueKey<String>).value.substring('draft '.length)).join(', '),
    numbers,
    reason: 'the page lists only what the machine keeps, newest first',
  );
}
