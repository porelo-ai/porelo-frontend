// Linux only: planning is opened on this computer, and on Windows this computer is a WSL distribution there, which this fleet does not list.
@Tags(<String>['linux'])
library;

import 'dart:async';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/src/app/machines.dart' show Machine;
import 'package:porelo_frontend/src/app/shell_model.dart' show Section, ShellPlace;
import 'package:porelo_planning/porelo_planning.dart';
import 'package:porelo_planning/src/board.dart' show BoardViewing, SaveTracker;
import 'package:porelo_planning/src/plans.dart' show PlansPages;

import '../features/step/a_backend_with_planning_details.dart';
import '../features/step/i_keep_editing_planning_moves.dart';
import '../features/step/planning_asks_to_wait_for_the_save.dart';
import '../features/step/the_planning_move_reply_arrives.dart';
import '../features/step/the_planning_move_reply_is_held.dart';
import '../features/step/the_planning_story_was_closed_in.dart';
import '../features/support/planning_details.dart';
import '../features/support/world.dart';

/// The rows of the board's and the plans' block in the window's rail.
void main() {
  Future<void> start(WidgetTester tester) async {
    await aBackendWithPlanningDetails(tester);
    await World.startApp(tester);
    await World.settle(tester);
  }

  Finder under(String words) => find.descendant(of: find.byKey(const Key('shell-rail')), matching: find.text(words));

  Future<void> openBoard(WidgetTester tester, BoardPlace place) async {
    World.openBoard(place);
    await World.settle(tester);
  }

  Future<void> openPlans(WidgetTester tester, PlansPlace place) async {
    World.openPlans(place);
    await World.settle(tester);
  }

  Future<void> pressPlans(WidgetTester tester) async {
    await tester.ensureVisible(World.plansRow());
    await World.settle(tester);
    await tester.tap(World.plansRow());
    await World.settle(tester);
  }

  // Harm: one block's row opens the other's page, or a person finds a row that leads nowhere any more.
  testWidgets('Board and Plans stand under the machine, each opening a page of its own block', (tester) async {
    await start(tester);
    final machine = World.machines.current.name;
    expect(World.boardRow(machine: machine), findsOneWidget);
    expect(World.plansRow(machine: machine), findsOneWidget);
    expect(tester.getTopLeft(World.plansRow()).dy, greaterThan(tester.getTopLeft(World.boardRow()).dy));
    expect(under('Planning'), findsNothing, reason: 'no row stands above the two');
    expect(under('Open work'), findsNothing);

    await tester.tap(World.boardRow());
    await World.settle(tester);
    expect(World.shell.place.block, 'board');
    expect(World.boardPlace.story, isNull);

    await pressPlans(tester);
    expect(World.shell.place.block, 'plans');
    expect(World.plansPlace.view, PlansView.plans);
    expect(tester.takeException(), isNull);
  });

  // Harm: with several machines a row opens the page of the machine in use, so work is started on the wrong one.
  testWidgets('each watched machine has both rows, and each opens the page of its own machine', (tester) async {
    await start(tester);
    final here = World.machines.current.name;
    await World.machines.add(const Machine(name: 'elsewhere', socketPath: '/unused'));
    await World.settle(tester);
    World.shell.toggleFold(ShellPlace.machineKey('elsewhere'));
    await World.settle(tester);
    expect(World.boardRow(machine: here), findsOneWidget);
    expect(World.plansRow(machine: here), findsOneWidget);

    for (final row in [World.boardRow(machine: 'elsewhere'), World.plansRow(machine: 'elsewhere')]) {
      expect(row, findsOneWidget);
      await tester.ensureVisible(row);
      await tester.tap(row);
      await World.settle(tester);
      expect(World.shell.place.blockPlace?.machine, 'elsewhere');
      expect(World.machines.current.name, here, reason: 'opening a page of another machine leaves the one in use');
    }
  });

  // Harm: a story opened from a card leaves no row that leads back to it, or stands under the other block.
  testWidgets('the row of an open story stands under the block it was opened from', (tester) async {
    await start(tester);
    await openBoard(tester, const BoardPlace(story: 'ST291'));
    final story = tester.getTopLeft(under('› ST291')).dy;
    expect(story, greaterThan(tester.getTopLeft(World.boardRow()).dy));
    expect(story, lessThan(tester.getTopLeft(World.plansRow()).dy), reason: 'the story stands under Board');

    await openPlans(tester, const PlansPlace(story: 'ST291', view: PlansView.plan));
    expect(under('› ST291'), findsOneWidget, reason: 'the board shows no story any more');
    expect(tester.getTopLeft(under('› ST291')).dy, greaterThan(tester.getTopLeft(World.plansRow()).dy));
    expectPlanningRail(tester, block: 'plans');
  });

  // Harm: with Board folded the rail highlights nothing, so the person cannot see where they are.
  testWidgets('a folded Board stands selected for its story', (tester) async {
    await start(tester);
    await openBoard(tester, const BoardPlace(story: 'ST291'));
    final key = (tester.widget(World.boardRow()).key! as ValueKey<String>).value;
    World.shell.toggleFold(key.substring('rail '.length));
    await World.settle(tester);

    expect(under('› ST291'), findsNothing);
    expectPlanningRail(tester);
  });

  // Harm: the story row leads to the issue opened under it, or to a story with another filter.
  testWidgets('the story row leads back to the story with the filter it came from', (tester) async {
    await start(tester);
    await openBoard(tester, const BoardPlace(story: 'ST291', issue: 'B541', filter: PlanningFilter.review));
    expectPlanningRail(tester);

    await tester.tap(under('› ST291'));
    await World.settle(tester);
    expect(World.boardPlace.story, 'ST291');
    expect(World.boardPlace.issue, isNull);
    expect(World.boardPlace.filter, PlanningFilter.review);
  });

  // Harm: Back from a story drops the filter, so the person lands on every story and loses the review list.
  testWidgets('Back from a story returns to the board with the filter it was opened from', (tester) async {
    await start(tester);
    await openBoard(tester, const BoardPlace(story: 'ST291', filter: PlanningFilter.review));
    World.shell.close();
    await World.settle(tester);

    expect(World.boardPlace.story, isNull);
    expect(World.boardPlace.filter, PlanningFilter.review);
  });

  // Harm: Left on a story leaves the keyboard below Board, so the menu cannot be walked back up to it.
  testWidgets('Left on a story moves to Board', (tester) async {
    await start(tester);
    await openBoard(tester, const BoardPlace(story: 'ST291'));
    await tester.tap(under('› ST291'));
    await World.settle(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await World.settle(tester);
    expect(World.boardPlace.story, isNull);
  });

  // Harm: an unknown count reads as nothing left to do.
  testWidgets('no row counts while the planner has not said', (tester) async {
    await start(tester);
    expect(
      find.byWidgetPredicate(
        (widget) => switch (widget.key) {
          ValueKey<String>(:final value) =>
            value.startsWith('rail-count block board') || value.startsWith('rail-count block plans'),
          _ => false,
        },
      ),
      findsNothing,
      reason: 'neither Board nor Plans says a count',
    );
  });

  String title(WidgetTester tester) => tester.widget<Text>(find.byKey(const Key('app-title'))).data ?? '';

  // Harm: the page of the plans does not say what it is, or every plan takes a row of its own.
  testWidgets('Plans opens the plans, its title saying Plans', (tester) async {
    await start(tester);
    expect(under('Plan'), findsNothing, reason: 'one plan is opened from Plans, not from a row of its own');
    await pressPlans(tester);
    expect(title(tester), endsWith('Plans'));
    expect(tester.takeException(), isNull);
  });

  // Harm: Back from a story opened in the plan lands on the board, so the person loses the plan they read it from.
  testWidgets('Back from a story opened in a plan returns to the plan', (tester) async {
    await start(tester);
    await openPlans(tester, const PlansPlace(story: 'ST291', view: PlansView.plan));

    World.shell.close();
    await World.settle(tester);
    expect(World.plansPlace.story, isNull);
    expect(World.plansPlace.view, PlansView.plan);
    expect(under('› ST291'), findsNothing, reason: 'the story row is gone once Back left the story');
  });

  // Harm: a plan opened from Plans is lost over a restart, or Back from it lands on the board, not on Plans.
  testWidgets('a plan opened by its id is kept over a restart, and Back from it returns to Plans', (tester) async {
    await start(tester);
    await openPlans(tester, const PlansPlace(view: PlansView.plan, plan: 'plan-a'));
    expect(World.plansPlace.plan, 'plan-a');

    await World.restartApp(tester);
    await World.settle(tester);
    expect(World.plansPlace.view, PlansView.plan);
    expect(World.plansPlace.plan, 'plan-a', reason: 'the plan is named by its id over the restart');

    World.shell.close();
    await World.settle(tester);
    expect(World.plansPlace.view, PlansView.plans);
    expect(World.plansPlace.plan, isNull);
    expect(tester.takeException(), isNull);
  });

  // Harm: after a restart the plans are lost and the person lands on the board.
  testWidgets('a restart keeps Plans open', (tester) async {
    await start(tester);
    await pressPlans(tester);
    await World.restartApp(tester);
    await World.settle(tester);
    expect(World.plansPlace.view, PlansView.plans);
    expect(World.plansRow(), findsOneWidget);
  });

  // Harm: a place kept under a block the window no longer has throws at the start, or opens an empty page.
  testWidgets('a place kept under the block of both pages opens the default page', (tester) async {
    await start(tester);
    await openBoard(tester, const BoardPlace());
    await World.settings.rememberShellNavigation({...World.shell.navigation, 'block': 'planning'});
    World.whereYouWere.dispose();
    await World.restartApp(tester);
    await World.settle(tester);
    expect(World.shell.section, Section.work);
    expect(World.boardRow(), findsOneWidget, reason: 'the board is one press away');
    expect(tester.takeException(), isNull);
  });

  // Harm: the two blocks hold their moves together, so leaving the plans loses one unseen or asks once for each block.
  testWidgets('leaving Plans for Board while a move is unsent asks once', (tester) async {
    await aBackendWithPlanningDetails(tester);
    await thePlanningStoryWasClosedIn(tester, 'ST293', 'Finished');
    await World.startApp(tester);
    await World.settle(tester);
    await pressPlans(tester);
    thePlanningMoveReplyIsHeld(tester).ignore();
    final board = tester.widget<PlansPages>(find.byType(PlansPages)).plans.boards.selected!;
    unawaited(board.reopen('ST293'));
    await World.settle(tester);
    expect(board.pending, isNotEmpty, reason: 'the move is on its way');

    await tester.ensureVisible(World.boardRow());
    await tester.tap(World.boardRow());
    await World.settle(tester);
    await planningAsksToWaitForTheSave(tester);
    await iKeepEditingPlanningMoves(tester);
    expect(find.byType(AlertDialog), findsNothing, reason: 'it was asked once');
    expect(World.shell.place.block, PlansBlock.blockId);

    await thePlanningMoveReplyArrives(tester);
    await tester.tap(World.boardRow());
    await World.settle(tester);
    expect(find.byType(AlertDialog), findsNothing);
    expect(World.shell.place.block, BoardBlock.blockId);
  });

  // Harm: at a narrow window the entry or the title is cut, so the person cannot read where they are.
  testWidgets('at 390 wide Board, Plans and their titles stand whole', (tester) async {
    await start(tester);
    await pressPlans(tester);
    tester.view.physicalSize = const Size(390, 800);
    await World.settle(tester);
    expect(tester.takeException(), isNull, reason: 'nothing overflows at 390 wide');
    expect(title(tester), endsWith('Plans'));
    final titled = tester.renderObject<RenderParagraph>(find.byKey(const Key('app-title')));
    expect(titled.didExceedMaxLines, isFalse, reason: 'the title is not cut');
    await openBoard(tester, const BoardPlace());
    final board = tester.renderObject<RenderParagraph>(find.byKey(const Key('app-title')));
    expect(board.didExceedMaxLines, isFalse, reason: 'nor is Board');

    // The rail stands in the drawer at this width; its rows are whole there.
    await tester.tap(find.byKey(const Key('open-rail')));
    await World.settle(tester);
    for (final words in ['Board', 'Plans']) {
      final row = tester.renderObject<RenderParagraph>(under(words));
      expect(row.didExceedMaxLines, isFalse, reason: 'the $words row is not cut');
      expect(row.size.width, greaterThanOrEqualTo(row.getMaxIntrinsicWidth(double.infinity) - 0.5));
    }
  });
}
