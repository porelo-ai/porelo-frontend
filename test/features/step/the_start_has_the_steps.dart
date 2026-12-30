import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: the start has the steps {'Machine & project, The task'}
Future<void> theStartHasTheSteps(WidgetTester tester, String steps) async {
  // Each step's mark is a button named by it, also where the row has no room for the words.
  final named = <String>[
    for (final each in tester.widgetList<Semantics>(find.byType(Semantics)))
      if (RegExp(r'^Step \d+: (.*)$').firstMatch(each.properties.label ?? '') case final mark?)
        if (World.startSteps.contains(mark.group(1))) mark.group(1)!,
  ];
  expect(named.join(', '), steps);
}
