// Linux only: planning is opened on this computer, and on Windows this computer is a WSL distribution there, which this fleet does not list.
@Tags(<String>['linux'])
library;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_planning/src/planning.dart' show PlanningFilter, PlanningPlace, PlanningView;

import '../features/step/a_backend_with_planning_details.dart';
import '../features/support/planning_details.dart';
import '../features/support/world.dart';

/// The rows of the planning block in the window's rail.
void main() {
  Future<void> start(WidgetTester tester) async {
    await aBackendWithPlanningDetails(tester);
    await World.startApp(tester);
    await World.settle(tester);
  }

  Finder under(String words) => find.descendant(of: find.byKey(const Key('shell-rail')), matching: find.text(words));

  Future<void> open(WidgetTester tester, PlanningPlace place) async {
    World.openPlanning(place);
    await World.settle(tester);
  }

  // Harm: the board and the open work are found only by opening Planning and looking for a switch on the page, and a
  // story opened from a card leaves no row that leads back to it.
  testWidgets('Board and Open work stand under Planning, the open story under the view it came from', (tester) async {
    await start(tester);
    expect(under('Board'), findsOneWidget, reason: 'Planning stands unfolded at a start');
    expect(under('Open work'), findsOneWidget);
    await open(tester, const PlanningPlace(story: 'ST291'));

    final story = tester.getTopLeft(under('› ST291')).dy;
    expect(story, greaterThan(tester.getTopLeft(under('Board')).dy));
    expect(story, lessThan(tester.getTopLeft(under('Open work')).dy), reason: 'the story stands under Board');

    await open(tester, const PlanningPlace(story: 'ST291', view: PlanningView.openWork));
    expect(tester.getTopLeft(under('› ST291')).dy, greaterThan(tester.getTopLeft(under('Open work')).dy));
  });

  // Harm: with Planning folded the rail highlights nothing, so the person cannot see where they are.
  testWidgets('a folded Planning stands selected for its views and story', (tester) async {
    await start(tester);
    await open(tester, const PlanningPlace(story: 'ST291'));
    World.shell.toggleFold(ShellPlace.blockKey('planning', World.machines.current.name, '1?view=board'));
    await World.settle(tester);

    expect(under('Board'), findsNothing);
    expectPlanningRail(tester);
  });

  // Harm: the story row leads to the issue opened under it, or to a story of another view or filter.
  testWidgets('the story row leads back to the story with the view and filter it came from', (tester) async {
    await start(tester);
    await open(
      tester,
      const PlanningPlace(story: 'ST291', issue: 'B541', view: PlanningView.openWork, filter: PlanningFilter.review),
    );
    expectPlanningRail(tester);

    await tester.tap(under('› ST291'));
    await World.settle(tester);
    expect(World.planningPlace.story, 'ST291');
    expect(World.planningPlace.issue, isNull);
    expect(World.planningPlace.view, PlanningView.openWork);
    expect(World.planningPlace.filter, PlanningFilter.review);
  });

  // Harm: Back from a story drops the filter, so the person lands on every story and loses the review list.
  testWidgets('Back from a story returns to the view and filter it was opened from', (tester) async {
    await start(tester);
    await open(tester, const PlanningPlace(story: 'ST291', view: PlanningView.openWork, filter: PlanningFilter.review));
    World.shell.close();
    await World.settle(tester);

    expect(World.planningPlace.story, isNull);
    expect(World.planningPlace.view, PlanningView.openWork);
    expect(World.planningPlace.filter, PlanningFilter.review);
  });

  // Harm: Left on Board leaves the keyboard below Planning, so the menu cannot be walked back up to it.
  testWidgets('Left on Board moves to Planning', (tester) async {
    await start(tester);
    await tester.tap(under('Board'));
    await World.settle(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await World.settle(tester);
    expect(World.shell.place.blockPlace?.place, '1?view=board');
  });

  // Harm: an unknown count reads as nothing left to build, or Planning carries one of its own that disagrees.
  testWidgets('no row counts while the planner has not said', (tester) async {
    await start(tester);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget.key is ValueKey<String> &&
            (widget.key! as ValueKey<String>).value.startsWith('rail-count block planning'),
      ),
      findsNothing,
      reason: 'neither Planning nor Open work says a count',
    );
  });

  String title(WidgetTester tester) => tester.widget<Text>(find.byKey(const Key('app-title'))).data ?? '';

  // Harm: the plan is reached only through the board's menu or not at all, and its page does not say what it is.
  testWidgets('Plan stands under Planning after Open work and opens the plan, its title saying Plan', (tester) async {
    await start(tester);
    expect(under('Plan'), findsOneWidget, reason: 'Plan stands under Planning beside Board and Open work');
    expect(tester.getTopLeft(under('Plan')).dy, greaterThan(tester.getTopLeft(under('Open work')).dy));

    await tester.ensureVisible(under('Plan'));
    await World.settle(tester);
    await tester.tap(under('Plan'));
    await World.settle(tester);
    expect(World.planningPlace.view, PlanningView.plan);
    expect(title(tester), endsWith('Plan'));
    expect(tester.takeException(), isNull);
  });

  // Harm: Back from a story opened in the plan lands on the board, so the person loses the plan they read it from.
  testWidgets('Back from a story opened in Plan returns to Plan', (tester) async {
    await start(tester);
    await open(tester, const PlanningPlace(story: 'ST291', view: PlanningView.plan));
    expect(tester.getTopLeft(under('› ST291')).dy, greaterThan(tester.getTopLeft(under('Plan')).dy));

    World.shell.close();
    await World.settle(tester);
    expect(World.planningPlace.story, isNull);
    expect(World.planningPlace.view, PlanningView.plan);
  });

  // Harm: after a restart the plan is lost and the person lands on the board.
  testWidgets('a restart keeps Plan open', (tester) async {
    await start(tester);
    await tester.ensureVisible(under('Plan'));
    await World.settle(tester);
    await tester.tap(under('Plan'));
    await World.settle(tester);
    await World.restartApp(tester);
    await World.settle(tester);
    expect(World.planningPlace.view, PlanningView.plan);
    expect(under('Plan'), findsOneWidget);
  });

  // Harm: at a narrow window the entry or the title is cut, so the person cannot read where they are.
  testWidgets('at 390 wide Plan and its title stand whole', (tester) async {
    await start(tester);
    await tester.ensureVisible(under('Plan'));
    await World.settle(tester);
    await tester.tap(under('Plan'));
    await World.settle(tester);
    tester.view.physicalSize = const Size(390, 800);
    await World.settle(tester);
    expect(tester.takeException(), isNull, reason: 'nothing overflows at 390 wide');
    expect(title(tester), endsWith('Plan'));
    final titled = tester.renderObject<RenderParagraph>(find.byKey(const Key('app-title')));
    expect(titled.didExceedMaxLines, isFalse, reason: 'the title is not cut');
    await open(tester, const PlanningPlace());
    final board = tester.renderObject<RenderParagraph>(find.byKey(const Key('app-title')));
    expect(board.didExceedMaxLines, isFalse, reason: 'nor is Board, the longer of the two');

    // The rail stands in the drawer at this width; its Plan row is whole there.
    await tester.tap(find.byKey(const Key('open-rail')));
    await World.settle(tester);
    final row = tester.renderObject<RenderParagraph>(under('Plan'));
    expect(row.didExceedMaxLines, isFalse, reason: 'the Plan row is not cut');
    expect(row.size.width, greaterThanOrEqualTo(row.getMaxIntrinsicWidth(double.infinity) - 0.5));
  });

  // Harm: after a restart Open work is lost.
  testWidgets('a restart keeps the planning view', (tester) async {
    await start(tester);
    await open(tester, const PlanningPlace(view: PlanningView.openWork));
    await World.restartApp(tester);
    await World.settle(tester);
    expect(World.planningPlace.view, PlanningView.openWork);
    expect(under('Open work'), findsOneWidget);
  });
}
