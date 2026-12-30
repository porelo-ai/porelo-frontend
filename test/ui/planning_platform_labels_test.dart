import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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

/// The window on its board, where [_story] carries no label yet: the mock board gives it some of its own.
Future<void> _unlabeled(WidgetTester tester) async {
  await aBackendWithPlanningDetails(tester);
  mockStory(_story)['labels'] = <String>[];
  await World.startApp(tester);
  await World.pressBoardRow(tester);
}

/// The planning board's platform labels in the window: set and cleared through a story's Labels dialog.
// The story the planner's fixture board holds, by its id there.
const _story = 'ST291'; // not-a-citation

void main() {
  // Harm: a story that concerns macOS cannot be marked so in the window, or its mark is not shown or not taken off.
  testWidgets('macos is set and cleared through a story\'s Labels dialog, and its chip follows', (tester) async {
    await _unlabeled(tester);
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
  testWidgets('the board shows windows and macos an item carries as symbols', (tester) async {
    await _unlabeled(tester);
    await _find(tester, 'Open story $_story');
    await _toggle(tester, _story, ['windows', 'macos']);
    await planningBack(tester);

    expect(World.boardPlace.story, isNull, reason: 'the board is shown');
    // The card shows a symbol for each label that fits and counts the rest; its tooltip names every label it carries.
    final symbols = find.byKey(Key('planning-symbols $_story'));
    await revealPlanning(tester, symbols);
    expect(symbols, findsOneWidget, reason: 'the board\'s card carries its labels');
    for (final (label, icon) in [('windows', Icons.window), ('macos', Icons.apple)]) {
      expect(
        find.descendant(
          of: find.descendant(of: symbols, matching: find.byKey(Key('planning-symbol $_story $label'))),
          matching: find.byIcon(icon),
        ),
        findsOneWidget,
        reason: 'the symbol of $label on the board\'s card',
      );
    }
    final names = find.ancestor(of: symbols, matching: find.byType(Tooltip)).first;
    expect(tester.widget<Tooltip>(names).message, 'windows\nmacos', reason: 'the tooltip names both');
  });
}
