import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/world.dart';

/// Usage: I offer the idea {idea} for discussion
Future<void> iOfferTheIdeaForDiscussion(WidgetTester tester, String idea) async {
  // Start discussion stands at the top of the board's first column, no longer in its menu.
  final start = find.byKey(const ValueKey<String>('planning-discuss-idea'));
  expect(start, findsOneWidget);
  // A disabled button takes the tap without a word, so it is asked first.
  expect(tester.widget<ButtonStyleButton>(start).enabled, isTrue, reason: 'Start discussion is disabled');
  await tester.ensureVisible(start);
  await tester.tap(start);
  await World.settle(tester);
  await tester.enterText(find.byKey(const Key('planning-idea-words')), idea);
  // Discuss is offered once the dialog has seen the words.
  await tester.pump();
  await tester.tap(find.byKey(const Key('planning-idea-discuss')));
  await World.settle(tester);
}
