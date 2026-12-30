import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: I go to the step {'The task'} by its mark
Future<void> iGoToTheStepByItsMark(WidgetTester tester, String title) async {
  final step = const <String>[
    'Machine & project',
    'Repositories',
    'The task',
    'More options',
    'Check and start',
  ].indexOf(title);
  await tester.tap(find.byKey(ValueKey<String>('wizard-step ${step + 1}')));
  await World.settle(tester);
}
