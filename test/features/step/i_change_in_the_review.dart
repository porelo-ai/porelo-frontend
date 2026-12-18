import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/world.dart';

/// Usage: I change {'The task'} in the review
Future<void> iChangeInTheReview(WidgetTester tester, String title) async {
  final row = find.ancestor(of: find.text(title), matching: find.byType(Row)).first;
  await tester.tap(find.descendant(of: row, matching: find.text('Change')));
  await World.settle(tester);
}
