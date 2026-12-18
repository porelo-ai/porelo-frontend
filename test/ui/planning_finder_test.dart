// Linux only: planning is opened on this computer, and on Windows this computer is a WSL distribution there, which this fleet does not list.
@Tags(<String>['linux'])
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/ui/page_explanation.dart';
import 'package:porelo_planning/src/board.dart' show BoardPages;

import '../features/step/a_backend_with_planning_details.dart';
import '../features/support/planning.dart';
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

/// The window with the stand-in's planning board read once, then left for Work.
Future<void> _fromWork(WidgetTester tester) async {
  await _onTheBoard(tester);
  World.shell.goTo(Section.work);
  await World.settle(tester);
}

/// The window on the stand-in's planning board.
Future<void> _onTheBoard(WidgetTester tester) async {
  await aBackendWithPlanningDetails(tester);
  await World.startApp(tester);
  await World.pressBoardRow(tester);
}

/// The planning board shown in the window's Planning, with no story or issue open over it.
void _expectBoard() {
  expect(World.shell.place.block, 'board');
  expect(World.boardPlace.story, isNull);
  expect(planningElement('board'), findsOneWidget);
  expect(planningElement('detail'), findsNothing);
}

void main() {
  // Harm: a story found from elsewhere in the window opens outside the window's history, so the back key strands it.
  testWidgets('the finder opens a story from Work, and the back key leads to the board', (tester) async {
    await _fromWork(tester);

    await _find(tester, 'Open story ST291');

    expect(World.shell.place.block, 'board');
    await expectPlanningCrumbs(tester, 'Board,ST291');
    expectPlanningDetail('Story source');
    expectPlanningDetail('# Story source', present: false);
    await planningBack(tester);
    _expectBoard();
  });

  // Harm: a page in Planning carries two titles, the window's own *Planning* head above the screen's head or breadcrumb.
  testWidgets('a planning page has one title, with the window\'s i in the screen\'s own head', (tester) async {
    void expectOneTitle(Finder page, {required bool board}) {
      expect(find.byType(PageHead), findsNothing, reason: 'the screen\'s head or breadcrumb is the one title');
      if (board) expect(find.descendant(of: page, matching: planningElement('board-info')), findsOneWidget);
      final info = find.descendant(
        of: page,
        matching: find.byKey(const ValueKey<String>('explanation-open block board')),
      );
      expect(info, findsOneWidget, reason: 'the i stands in the screen');
      // On the board in its toolbar; on a detail page at the end of its breadcrumb.
      if (board) {
        expect(find.descendant(of: planningElement('toolbar'), matching: info), findsOneWidget);
      } else {
        final line = find.ancestor(of: info, matching: find.byType(Wrap)).first;
        expect(find.descendant(of: line, matching: planningElement('crumb 0')), findsOneWidget);
      }
    }

    await _fromWork(tester);
    World.openBoard();
    await World.settle(tester);
    expectOneTitle(find.byType(BoardPages), board: true);
    await _find(tester, 'Open story ST291');
    expectOneTitle(planningElement('detail'), board: false);
    await _find(tester, 'Open issue B541');
    expectOneTitle(planningElement('detail'), board: false);
  });

  // Harm: a page's first-time words stand above its title, so the page reads from its middle.
  testWidgets('planning\'s first-time words stand under the page\'s title', (tester) async {
    await _onTheBoard(tester);
    // The words standing open, not the empty place a closed explanation keeps.
    final words = find.byKey(const ValueKey<String>('explanation-fold block board'));
    expect(find.descendant(of: find.byType(BoardPages), matching: words), findsOneWidget);
    // The board's title is the window's app bar; the screen's toolbar follows the words.
    final head = find.descendant(of: find.byType(AppBar), matching: find.text('Board')).first;
    expect(tester.getTopLeft(words).dy, greaterThanOrEqualTo(tester.getBottomLeft(head).dy));
    final toolbar = planningElement('board-info');
    expect(tester.getBottomLeft(words).dy, lessThanOrEqualTo(tester.getTopLeft(toolbar).dy));

    // Opening a story moves the words under its breadcrumb; they stay open, as nobody has closed them yet.
    await _find(tester, 'Open story ST291');
    final moved = find.descendant(of: planningElement('detail'), matching: words);
    expect(moved, findsOneWidget);
    final crumb = planningElement('crumb 0');
    expect(tester.getTopLeft(moved).dy, greaterThanOrEqualTo(tester.getBottomLeft(crumb).dy));

    // And closing them there closes them.
    await tester.tap(moved);
    await World.settle(tester);
    expect(words, findsNothing);
  });

  // Harm: an issue found from elsewhere skips its story on the way back.
  testWidgets('the finder opens an issue from Work, and the back key leads to its story, then the board', (
    tester,
  ) async {
    await _fromWork(tester);

    await _find(tester, 'Open issue B541');

    await expectPlanningCrumbs(tester, 'Board,ST291,B541');
    expectPlanningDetail('Only confirmed work is published');
    await planningBack(tester);
    await expectPlanningCrumbs(tester, 'Board,ST291');
    await planningBack(tester);
    _expectBoard();
  });

  // Harm: the back key retraces the path that led to a story, reopening an issue or another story instead of the board.
  testWidgets('the back key on a story reached through its issue\'s breadcrumb leads to the board, not the issue', (
    tester,
  ) async {
    await _onTheBoard(tester);
    await tapPlanning(tester, planningElement('story ST291'));
    await tapPlanning(tester, planningElement('issue B541'));
    await expectPlanningCrumbs(tester, 'Board,ST291,B541');

    await tapPlanning(tester, planningElement('crumb 1'));
    await expectPlanningCrumbs(tester, 'Board,ST291');
    await planningBack(tester);

    _expectBoard();
  });

  // Harm: the back key on a story found from another story returns to that other story instead of the board.
  testWidgets('the back key on a story found from another story leads to the board', (tester) async {
    await _onTheBoard(tester);
    await tapPlanning(tester, planningElement('story ST294'));
    await expectPlanningCrumbs(tester, 'Board,ST294');

    await _find(tester, 'Open story ST291');
    await expectPlanningCrumbs(tester, 'Board,ST291');
    await planningBack(tester);

    _expectBoard();
  });

  // Harm: a web page found in the finder is opened past the window's opener, or at an address the machine never gave.
  testWidgets('the finder opens an issue\'s web page through the window\'s opener, at the machine\'s address', (
    tester,
  ) async {
    // The window's opener, which the world records in place of the desktop's.
    await _fromWork(tester);

    await _find(tester, 'Open issue B541 in browser');

    expect(World.opened, [Uri.parse('https://example.org/issues/B541')]);
  });
}
