import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/step/a_backend_with_planning_details.dart';
import '../features/support/planning_details.dart';
import '../features/support/world.dart';

/// Finds [words] in the window's finder and runs it.
Future<void> _find(WidgetTester tester, String words) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await World.settle(tester);
  await tester.enterText(find.byKey(const Key('command-query')), words);
  await World.settle(tester);
  await tester.tap(find.widgetWithText(ListTile, words));
  await World.settle(tester);
}

/// Opens the Labels dialog of [item], toggles each of [labels] and saves.
Future<void> _toggle(WidgetTester tester, String item, List<String> labels) async {
  await tester.tap(find.byKey(Key('planning-labels-edit $item')));
  await World.settle(tester);
  for (final label in labels) {
    await tester.tap(find.byKey(Key('planning-label-choice $label')));
    await World.settle(tester);
  }
  await tester.tap(find.byKey(const Key('planning-labels-save')));
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
  await World.settle(tester);
}

/// The planning board's platform labels in the window: set and cleared through a story's Labels dialog.
// The story the planner's fixture board holds, by its id there.
const _story = 'ST291'; // not-a-citation

void main() {
  // Harm: a story that concerns macOS cannot be marked so in the window, or its mark is not shown or not taken off.
  testWidgets('macos is set and cleared through a story\'s Labels dialog, and its chip follows', (tester) async {
    await aBackendWithPlanningDetails(tester);
    await World.startApp(tester);
    await tester.tap(World.planningRow());
    await World.settle(tester);
    await _find(tester, 'Open story $_story');

    await tester.tap(find.byKey(Key('planning-labels-edit $_story')));
    await World.settle(tester);
    expect(find.byKey(const Key('planning-labels-platforms')), findsOneWidget, reason: 'the platforms are offered');
    await tester.tap(find.byKey(const Key('planning-labels-cancel')));
    await World.settle(tester);

    await _toggle(tester, _story, ['usability', 'macos']);
    expect(
      World.planning.labelsCalls.last['labels'],
      containsAll(['usability', 'macos']),
      reason: 'the planner is asked for macos beside a topic',
    );
    expect(find.byKey(Key('planning-label $_story macos')), findsOneWidget, reason: 'its chip is shown');
    expect(find.byKey(Key('planning-label $_story usability')), findsOneWidget, reason: 'the topic\'s chip too');

    await _toggle(tester, _story, ['macos']);
    final after = World.planning.labelsCalls.last['labels'];
    expect(after, isNot(contains('macos')), reason: 'macos taken off');
    expect(after, contains('usability'), reason: 'the topic kept');
    expect(find.byKey(Key('planning-label $_story macos')), findsNothing, reason: 'its chip is gone');
  });

  // Harm: an item that runs on Windows or macOS is marked so by the planner, and the board does not show it.
  testWidgets('the board shows windows and macos an item carries as chips', (tester) async {
    await aBackendWithPlanningDetails(tester);
    await World.startApp(tester);
    await tester.tap(World.planningRow());
    await World.settle(tester);
    await _find(tester, 'Open story $_story');
    await _toggle(tester, _story, ['windows', 'macos']);
    await planningBack(tester);

    expect(World.planningPlace.story, isNull, reason: 'the board is shown');
    // The card's line shows what fits as chips and counts the rest; its tooltip names every label it carries.
    final line = find.byKey(Key('planning-labels-line $_story'));
    await revealPlanning(tester, line);
    expect(line, findsOneWidget, reason: 'the board\'s card carries a labels line');
    expect(
      tester.widget<Tooltip>(line).message,
      allOf(contains('windows'), contains('macos')),
      reason: 'windows and macos on the board\'s card',
    );
  });
}
