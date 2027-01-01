// Linux only: planning is opened on this computer, and on Windows this computer is a WSL distribution there, which this fleet does not list.
@Tags(<String>['linux'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:porelo_frontend/src/app/shell_model.dart';

import '../features/step/a_backend_with_planning_details.dart';
import '../features/support/planning.dart';
import '../features/support/world.dart';

/// The stand-in's board grown to the size of the porelo projects' own: [stories] stories, each with [issues] issues,
/// spread over every state the board reports.
Map<String, dynamic> _largeBoard({int stories = 360, int issues = 4}) {
  final board = planningFixture();
  final states = [for (final state in planningMaps(board, 'states')) state['name'] as String];
  final template = planningMaps(board, 'stories').firstWhere((story) => (story['issues'] as List).isNotEmpty);
  final issue = (template['issues'] as List).cast<Map<String, dynamic>>().first;
  const priorities = ['Highest', 'High', 'Medium', 'Low'];
  board['stories'] = [
    for (var s = 0; s < stories; s++)
      {
        'id': 'ST${1000 + s}',
        'sortKey': 'ST${1000 + s}',
        'shortName': 'ST${1000 + s}',
        'title': 'Story number $s of the large board, with a title as long as a real one is',
        'state': states[s % states.length],
        'priority': priorities[s % priorities.length],
        'link': 'https://example.org/stories/ST${1000 + s}',
        'description': '',
        'issues': [
          for (var i = 0; i < issues; i++)
            {
              ...issue,
              'id': 'PJ${10000 + s * issues + i}',
              'sortKey': 'PJ${10000 + s * issues + i}',
              'shortName': 'PJ${10000 + s * issues + i}',
              'title': 'Issue $i of story $s',
              'state': 'Backlog',
            },
        ],
      },
  ];
  board['work'] = planningMaps(board, 'work');
  return board;
}

/// The widgets Flutter builds or builds again while [run] runs.
Future<int> _built(Future<void> Function() run) async {
  var built = 0;
  debugOnRebuildDirtyWidget = (_, _) => built++;
  try {
    await run();
  } finally {
    debugOnRebuildDirtyWidget = null;
  }
  return built;
}

/// The workflow's first state, as the board the screen's stand-in reports names it.
final _first = planningMaps(planningFixture(), 'states').first['name'] as String;

/// The cards built in the lane of the workflow's first state.
final _ideaCards = find.descendant(
  of: find.byKey(Key('planning-state $_first'), skipOffstage: false),
  matching: find.byWidgetPredicate(
    (widget) => widget.key is ValueKey<String> && (widget.key! as ValueKey<String>).value.startsWith('planning-card '),
  ),
);

/// The planning cards built, on screen or not: `planning-card-open ` and the like are parts of a card, not cards.
int _cardsBuilt() => find
    .byWidgetPredicate(
      (widget) =>
          widget.key is ValueKey<String> && (widget.key! as ValueKey<String>).value.startsWith('planning-card '),
      skipOffstage: false,
    )
    .evaluate()
    .length;

/// One return to Planning: the widgets built from a click on Planning until the board stands, and while the lane of
/// the workflow's first state is folded and unfolded on it, with the most cards standing at any point between. That
/// the lane folded and came back is checked between them, so a tap that missed cannot pass as a fold that builds little.
Future<({int open, int fold, int cards})> _openAndFold(WidgetTester tester) async {
  World.shell.goTo(Section.work);
  await World.settle(tester);
  final open = await _built(() async {
    await World.pressBoardRow(tester);
  });
  expect(find.byKey(const Key('planning-board')), findsOneWidget);
  var cards = _cardsBuilt();
  final button = find.byKey(Key('planning-fold-state $_first'));
  expect(button.hitTestable(), findsOneWidget);
  expect(_ideaCards, findsWidgets, reason: 'the lane shows its cards before the fold');
  var fold = await _built(() async {
    await tester.tap(button);
    await tester.pump();
  });
  expect(_ideaCards, findsNothing, reason: 'the lane is folded');
  fold += await _built(() async {
    await tester.tap(button);
    await tester.pump();
  });
  expect(_ideaCards, findsWidgets, reason: 'the lane is unfolded again');
  if (_cardsBuilt() > cards) cards = _cardsBuilt();
  return (open: open, fold: fold, cards: cards);
}

/// Puts [board] in place of the one shown, away from Planning.
Future<void> _show(WidgetTester tester, Map<String, dynamic> board) async {
  World.shell.goTo(Section.work);
  await World.settle(tester);
  World.planning.boards['checkout'] = board;
  World.planning.push('checkout', board);
  await World.settle(tester);
}

void main() {
  // Harm: on a board of the porelo projects' size, opening Planning, again on every return to it, or folding a lane
  // holds the window's only thread for seconds, long enough that the desktop offers to end the window.
  //
  // What is counted is what Flutter builds, never time, so no load of the host moves it. At 1600 by 1000 the pinned
  // screen's small and large board stand 20 and 42 cards, build 4417 and 6245 widgets to open and 3654 and 6292 to fold
  // and unfold a lane: up to 2.1 times as many. One that builds every card of a lane stands 39 and 360, and builds 6628
  // and 40713, and 3828 and 15560: at least 4 times as many. A slowness that builds nothing more, such as a slow
  // layout, is not seen here.
  testWidgets('a board of 360 stories opens and folds a lane with about as much built as a small one', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await aBackendWithPlanningDetails(tester);
    await World.startApp(tester);
    final smallBoard = World.planning.boards['checkout']!;
    final largeBoard = _largeBoard();
    // Each board is visited once uncounted first, so what only a first visit builds falls on neither count.
    await _openAndFold(tester);
    await _show(tester, largeBoard);
    await _openAndFold(tester);
    expect(find.byKey(const Key('planning-card ST1000')), findsOneWidget, reason: 'the large board is shown');

    await _show(tester, smallBoard);
    final small = await _openAndFold(tester);
    expect(find.byKey(const Key('planning-card ST1000'), skipOffstage: false), findsNothing, reason: 'the small board');
    await _show(tester, largeBoard);
    final large = await _openAndFold(tester);
    expect(find.byKey(const Key('planning-card ST1000')), findsOneWidget, reason: 'the large board is shown');

    final said = 'small board: $small; large board: $large';
    expect(large.cards, lessThanOrEqualTo(small.cards * 2.5), reason: said);
    expect(large.open, lessThanOrEqualTo(small.open * 2.5), reason: said);
    expect(large.fold, lessThanOrEqualTo(small.fold * 2.5), reason: said);
  });
}
