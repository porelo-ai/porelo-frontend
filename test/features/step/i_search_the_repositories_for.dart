import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: I search the repositories for {'web'}
Future<void> iSearchTheRepositoriesFor(WidgetTester tester, String typed) async {
  // The leaf head keeps its repository filter in sight.
  final filter = find.byWidgetPredicate(
    (widget) => widget is TextField && '${widget.key}'.startsWith("[<'list-filter forge-repositories "),
  );
  expect(filter, findsOneWidget, reason: 'the filter of the Repositories list');
  await tester.enterText(filter, typed);
  await World.settle(tester);
}
