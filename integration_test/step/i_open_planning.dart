import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/e2e.dart';
import '../support/story_play.dart';

/// What the planning place shows once it is past looking for the planner: the board or its choice of project.
final theBoard = find.byWidgetPredicate(
  (widget) =>
      widget.key == const Key('planning-project') ||
      // The board names its project only in the tooltip of its info button.
      (widget is Tooltip &&
          widget.key == const Key('planning-board-info') &&
          (widget.message ?? '').startsWith('The stories of project ')),
);

/// What the planning place says instead of a board where the machine has no planner, or null where it says no such thing.
String? planningNotOffered(WidgetTester tester) => tester
    .widgetList<Text>(find.byKey(const Key('planning-not-reached')))
    .map((each) => each.data)
    .nonNulls
    .where((each) => each.startsWith('The planner is not installed'))
    .firstOrNull;

/// Usage: I open Planning
Future<void> iOpenPlanning(WidgetTester tester) => played(
  tester,
  '2 the person opens Planning',
  () async {
    await toThePlace(tester, 'planning');
    await until(
      tester,
      () => theBoard.evaluate().isNotEmpty || planningNotOffered(tester) != null,
      within: const Duration(minutes: 2),
      asked: () =>
          'asked for the board or its choice of project; on screen: '
          '${tester.widgetList<Text>(find.byType(Text)).map((each) => each.data).nonNulls.join(' / ')}',
    );
    if (planningNotOffered(tester) case final said?) fail('asked for the board; the window says: $said');
  },
  leansOn: 'window-planner',
  goesOn: true,
);
