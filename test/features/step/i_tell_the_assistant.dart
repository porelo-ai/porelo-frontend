import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: I tell the assistant {words}
///
/// Presses *Start assistant* at the top of the board's first column and answers its first step.
Future<void> iTellTheAssistant(WidgetTester tester, String words) async {
  final start = find.byKey(const ValueKey<String>('planning-start-assistant'));
  expect(start, findsOneWidget);
  // A disabled button takes the tap without a word, so it is asked first.
  expect(tester.widget<ButtonStyleButton>(start).enabled, isTrue, reason: 'Start assistant is disabled');
  await tester.ensureVisible(start);
  await tester.tap(start);
  await World.settle(tester);
  await tester.enterText(find.byKey(const Key('assistant-words')), words);
  await tester.pump();
  await tester.tap(find.byKey(const Key('wizard-next')));
  await World.settle(tester);
}
