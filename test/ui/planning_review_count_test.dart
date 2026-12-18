// Linux only: planning is opened on this computer, and on Windows this computer is a WSL distribution there, which this fleet does not list.
@Tags(<String>['linux'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_planning/porelo_planning.dart' show PlanningFilter;

import '../features/support/world.dart';

/// A project's board where [review] stories stand in Review, the state its work rule ends in, beside one still ready.
Map<String, dynamic> _board({required int review}) => {
  'states': [
    {'name': 'Ready', 'kind': 'WAITING'},
    {'name': 'Implementing', 'kind': 'WORKING'},
    {'name': 'Review', 'kind': 'REVIEW'},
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
  // Harm: the stories waiting for the person's review are seen only on the board, so the board's row does not lead to
  // them.
  testWidgets("the board's row opens the review list while stories wait over any project", (tester) async {
    await World.startBackend(World.work);
    World.backend.theProjectsItHas = [
      Project.from({'name': 'checkout'}),
      Project.from({'name': 'billing'}),
    ];
    World.planning.boards['checkout'] = _board(review: 2);
    World.planning.boards['billing'] = _board(review: 3);
    await World.startApp(tester);
    await World.settle(tester);

    await tester.tap(World.boardRow());
    await World.settle(tester);
    expect(World.shell.place.block, 'board');
    expect(World.boardPlace.filter, PlanningFilter.review);
  });

  // Harm: the row says stories wait, and pressing it shows a board where none waits.
  testWidgets('pressing the row opens a project that has stories in review', (tester) async {
    await World.startBackend(World.work);
    World.backend.theProjectsItHas = [
      Project.from({'name': 'checkout'}),
      Project.from({'name': 'billing'}),
    ];
    World.planning.boards['checkout'] = _board(review: 0);
    // A project not shown is counted from the planner's list of projects, never from its board: its board says none
    // waits, so a row that read it would not open it.
    World.planning.boards['billing'] = _board(review: 0);
    World.planning.needsYouOf['billing'] = 3;
    await World.startApp(tester);
    await World.settle(tester);
    expect(World.planning.followed, {'checkout'});

    await tester.tap(World.boardRow());
    await World.settle(tester);
    expect(World.boardPlace.project, 'billing');
    expect(World.boardPlace.filter, PlanningFilter.review);
  });

  // Harm: the title bar says the same for both blocks, so it does not tell the board from the plans.
  testWidgets('the title bar names the board and the plans', (tester) async {
    await World.startBackend(World.work);
    World.backend.theProjectsItHas = [
      Project.from({'name': 'checkout'}),
    ];
    World.planning.boards['checkout'] = _board(review: 1);
    await World.startApp(tester);
    World.openBoard();
    await World.settle(tester);
    final title = find.descendant(of: find.byType(AppBar), matching: find.text('Board'));
    expect(title, findsOneWidget);

    World.openPlans();
    await World.settle(tester);
    expect(find.descendant(of: find.byType(AppBar), matching: find.text('Plans')), findsOneWidget);
  });
}
