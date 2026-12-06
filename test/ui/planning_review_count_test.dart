import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_planning/src/planning.dart' show PlanningFilter, PlanningPlace, PlanningView;

import '../features/support/world.dart';

/// A project's board where [review] stories stand in Review, the state its work rule ends in, beside one still ready.
Map<String, dynamic> _board({required int review}) => {
  'states': [
    {'name': 'Ready', 'kind': 'WAITING'},
    {'name': 'Implementing', 'kind': 'WORKING'},
    {'name': 'Review', 'kind': 'WAITING'},
  ],
  'phases': [
    {
      'name': 'Work',
      'states': ['Ready', 'Implementing', 'Review'],
    },
  ],
  'work': [
    {
      'state': 'Implementing',
      'from': ['Ready'],
      'done': 'Review',
    },
  ],
  'stories': [
    {'id': 'StoryReady', 'title': 'A story still to build', 'state': 'Ready', 'issues': <Map<String, dynamic>>[]},
    for (var i = 0; i < review; i++)
      {
        'id': 'Story$i',
        'title': 'A story waiting for review $i',
        'state': 'Review',
        'issues': <Map<String, dynamic>>[],
      },
  ],
  'open': {
    'states': <Object>[],
    'blocked': 0,
    'sizes': <Object>[],
    'unsized': 0,
    'left': 0,
    'unestimated': 0,
    'review': 0,
  },
  'revision': 'initial',
};

void main() {
  // The count on the planning block's top row, not that of Open work under it.
  final count = find.byWidgetPredicate(
    (widget) =>
        widget is Text &&
        widget.key is ValueKey<String> &&
        (widget.key! as ValueKey<String>).value.startsWith('rail-count block planning - ') &&
        !(widget.key! as ValueKey<String>).value.contains('openWork'),
  );

  // Harm: the stories waiting for the person's review are seen only on the board, a project the planner serves is left
  // out of the count, or the count stands beside Needs you over a page that says nothing waits.
  testWidgets("the planner's stories in review are counted on its own row over every project", (tester) async {
    await World.startBackend(World.work);
    World.backend.theProjectsItHas = [
      Project.from({'name': 'checkout'}),
      Project.from({'name': 'billing'}),
    ];
    World.planning.boards['checkout'] = _board(review: 2);
    World.planning.boards['billing'] = _board(review: 3);
    await World.startApp(tester);
    await World.settle(tester);

    expect(tester.widget<Text>(count).data, '5');
    expect(find.descendant(of: find.byKey(const ValueKey('rail attention')), matching: find.text('5')), findsNothing);
    expect(find.byTooltip('5 stories wait for your review'), findsOneWidget);

    await tester.tap(count);
    await World.settle(tester);
    expect(World.shell.place.block, 'planning');
    expect(World.planningPlace.filter, PlanningFilter.review);
  });

  // Harm: the count says stories wait, and pressing it shows a board where none waits.
  testWidgets('pressing the review count opens a project that has stories in review', (tester) async {
    await World.startBackend(World.work);
    World.backend.theProjectsItHas = [
      Project.from({'name': 'checkout'}),
      Project.from({'name': 'billing'}),
    ];
    World.planning.boards['checkout'] = _board(review: 0);
    World.planning.boards['billing'] = _board(review: 3);
    await World.startApp(tester);
    await World.settle(tester);

    expect(tester.widget<Text>(count).data, '3');
    await tester.tap(count);
    await World.settle(tester);
    expect(World.planningPlace.project, 'billing');
    expect(World.planningPlace.filter, PlanningFilter.review);
  });

  // Harm: the title bar says Planning whichever view is open, so it does not tell Board from Open work.
  testWidgets('the title bar names the view opened under Planning', (tester) async {
    await World.startBackend(World.work);
    World.backend.theProjectsItHas = [
      Project.from({'name': 'checkout'}),
    ];
    World.planning.boards['checkout'] = _board(review: 1);
    await World.startApp(tester);
    World.openPlanning();
    await World.settle(tester);
    final title = find.descendant(of: find.byType(AppBar), matching: find.text('Board'));
    expect(title, findsOneWidget);

    World.openPlanning(const PlanningPlace(view: PlanningView.openWork));
    await World.settle(tester);
    expect(find.descendant(of: find.byType(AppBar), matching: find.text('Open work')), findsOneWidget);
  });
}
