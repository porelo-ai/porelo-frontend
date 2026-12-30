// Linux only: planning is opened on this computer, and on Windows this computer is a WSL distribution there, which this fleet does not list.
@Tags(<String>['linux'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_contracts_daemon/common.dart' as contract;
import 'package:porelo_frontend/client.dart';

import '../features/support/world.dart';
import '../support/said.dart';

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
      'then': null,
      'blocked': null,
      'per': 'story',
      'modes': ['UNATTENDED'],
      'order': 'Build it.',
      'models': <String, String>{},
    },
  ],
  'stories': [
    {
      'id': 'StoryReady',
      'sortKey': 'StoryReady',
      'shortName': 'StoryReady',
      'title': 'A story still to build',
      'state': 'Ready',
      'issues': <Map<String, dynamic>>[],
    },
    for (var i = 0; i < review; i++)
      {
        'id': 'Story$i',
        'sortKey': 'Story$i',
        'shortName': 'Story$i',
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
  // Harm: the board opens with stories missing, and nothing says that a filter nobody chose holds them back.
  testWidgets("the board's row opens the board with every story while stories wait for a review", (tester) async {
    await World.startBackend(World.work);
    World.backend.theProjectsItHas = [
      Project.from(said(contract.Project.fromJson, {'name': 'checkout'})),
      Project.from(said(contract.Project.fromJson, {'name': 'billing'})),
    ];
    World.planning.boards['checkout'] = _board(review: 2);
    World.planning.boards['billing'] = _board(review: 3);
    await World.startApp(tester);
    await World.settle(tester);

    await tester.tap(World.boardRow());
    await World.settle(tester);
    expect(World.shell.place.block, 'board');
    expect(World.boardPlace.filter, isNull);
    expect(find.text('A story still to build'), findsOneWidget, reason: 'it waits for no review, and is shown too');
  });

  // Harm: pressing the row moves the person to another project than the one they work on.
  testWidgets('pressing the row opens the project last shown, though another has stories in review', (tester) async {
    await World.startBackend(World.work);
    World.backend.theProjectsItHas = [
      Project.from(said(contract.Project.fromJson, {'name': 'checkout'})),
      Project.from(said(contract.Project.fromJson, {'name': 'billing'})),
    ];
    World.planning.boards['checkout'] = _board(review: 0);
    World.planning.boards['billing'] = _board(review: 0);
    World.planning.needsYouOf['billing'] = 3;
    await World.startApp(tester);
    await World.settle(tester);
    expect(World.planning.followed, {'checkout'});

    await tester.tap(World.boardRow());
    await World.settle(tester);
    expect(World.planning.followed, {'checkout'}, reason: 'the board of billing is not opened');
    expect(World.boardPlace.filter, isNull);
    expect(find.text('A story still to build'), findsOneWidget);
  });

  // Harm: the title bar says the same for both blocks, so it does not tell the board from the plans.
  testWidgets('the title bar names the board and the plans', (tester) async {
    await World.startBackend(World.work);
    World.backend.theProjectsItHas = [
      Project.from(said(contract.Project.fromJson, {'name': 'checkout'})),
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
