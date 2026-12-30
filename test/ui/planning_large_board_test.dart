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

/// The wall time [run] takes, in milliseconds.
Future<int> _timed(Future<void> Function() run) async {
  final watch = Stopwatch()..start();
  await run();
  return watch.elapsedMilliseconds;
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

/// One return to Planning: the wall time, in milliseconds, of a click on Planning until the board stands, and of
/// folding and unfolding the lane of the workflow's first state on it, with the most cards built at any point between.
/// Only the click and its pumps are timed; that the lane folded and came back is checked between them, so a tap that
/// missed cannot pass as a fast fold.
Future<({int open, int fold, int cards})> _openAndFold(WidgetTester tester) async {
  World.shell.goTo(Section.work);
  await World.settle(tester);
  final open = await _timed(() async {
    await World.pressBoardRow(tester);
  });
  expect(find.byKey(const Key('planning-board')), findsOneWidget);
  var cards = _cardsBuilt();
  final button = find.byKey(Key('planning-fold-state $_first'));
  expect(button.hitTestable(), findsOneWidget);
  expect(_ideaCards, findsWidgets, reason: 'the lane shows its cards before the fold');
  var fold = await _timed(() async {
    await tester.tap(button);
    await tester.pump();
  });
  expect(_ideaCards, findsNothing, reason: 'the lane is folded');
  fold += await _timed(() async {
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
  // Two guards. The first counts the cards built, which no load of the host moves: a board that builds only what is in
  // view builds about as many for 360 stories as for 35, one that builds every card, or every card of a lane, ten
  // times as many: at 1600 by 1000 the pinned screen builds 24 and 51, one that builds every card of a lane 39 and 360.
  // The second, coarse, is wall time in debug under `flutter test`, the two boards returned to in turn
  // five times each and each side taken as its fastest return, so a burst of load falls on both alike or is dropped.
  // A board that built every card at once took 4.7 to 4.8 times as long to open as the small one and 3.0 to 4.1 times
  // as long to fold and unfold a lane; one that builds only what is in view 0.85 to 1.5 and 0.77 to 1.3 times.
  testWidgets('a board of 360 stories builds about as many cards, and opens and folds a lane as fast, as a small one', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await aBackendWithPlanningDetails(tester);
    await World.startApp(tester);
    final smallBoard = World.planning.boards['checkout']!;
    final largeBoard = _largeBoard();
    // Each board is visited once untimed first, which also pays for what any first build pays.
    await _openAndFold(tester);
    await _show(tester, largeBoard);
    await _openAndFold(tester);
    expect(find.byKey(const Key('planning-card ST1000')), findsOneWidget, reason: 'the large board is shown');

    final small = <({int open, int fold, int cards})>[];
    final large = <({int open, int fold, int cards})>[];
    for (var i = 0; i < 5; i++) {
      await _show(tester, smallBoard);
      small.add(await _openAndFold(tester));
      expect(find.byKey(const Key('planning-card ST1000'), skipOffstage: false), findsNothing, reason: 'small, $i');
      await _show(tester, largeBoard);
      large.add(await _openAndFold(tester));
      expect(find.byKey(const Key('planning-card ST1000')), findsOneWidget, reason: 'the large board is shown, $i');
    }
    int best(List<({int open, int fold, int cards})> samples, int Function(({int open, int fold, int cards})) of) =>
        samples.map(of).reduce((a, b) => a < b ? a : b);
    int most(List<({int open, int fold, int cards})> samples) =>
        samples.map((each) => each.cards).reduce((a, b) => a > b ? a : b);
    final said =
        'small board: ${most(small)} cards, open ${best(small, (each) => each.open)} ms, '
        'fold ${best(small, (each) => each.fold)} ms; large board: ${most(large)} cards, '
        'open ${best(large, (each) => each.open)} ms, fold ${best(large, (each) => each.fold)} ms';
    expect(most(large), lessThanOrEqualTo(most(small) * 2.5), reason: said);
    expect(best(large, (each) => each.open), lessThan(best(small, (each) => each.open) * 3), reason: said);
    expect(best(large, (each) => each.fold), lessThan(best(small, (each) => each.fold) * 2.75), reason: said);
  });
}
