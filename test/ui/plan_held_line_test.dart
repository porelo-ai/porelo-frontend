// Linux only: planning is opened on this computer, and on Windows this computer is a WSL distribution there, which this fleet does not list.
@Tags(<String>['linux'])
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';

import 'package:porelo_frontend/src/app/machines.dart' show Machine;
import 'package:porelo_frontend/src/app/shell_model.dart' show Section, ShellPlace;

import '../features/step/i_open_the_planning_board.dart';
import '../features/support/world.dart';

/// The planning board's held line in the window: why the plan starts nothing, and the way to the machine's page, where
/// the person lifts the hold.
void main() {
  /// The planner's running work of checkout, held by the account's starts with [holds].
  Map<String, dynamic> heldBy(List<Map<String, dynamic>> holds) => {
    'runs': <Object>[],
    'needsYou': <Object>[],
    'planHeld': [
      {'code': 'STARTS_HELD', 'text': 'The account\'s starts are held.', 'holds': holds},
    ],
  };

  Future<void> onTheBoard(WidgetTester tester, Map<String, dynamic> work) async {
    await World.startBackend(World.work);
    World.backend.theProjectsItHas = [
      Project.from({'name': 'checkout'}),
    ];
    World.planning.projectWork['checkout'] = work;
    await World.startApp(tester);
    await iOpenThePlanningBoard(tester);
    await World.settle(tester);
  }

  // Harm: the plan starts nothing and the person neither learns why nor finds where to lift the hold.
  testWidgets('a plan held by an emergency stop says so and opens the machine\'s page', (tester) async {
    await onTheBoard(
      tester,
      heldBy([
        {'kind': 'emergency', 'id': 'e-1', 'liftable': true, 'since': '2026-12-10T19:08:02Z', 'by': 'person:socket'},
      ]),
    );

    expect(find.byKey(const Key('plan-held-line')), findsOneWidget);
    expect(find.byKey(const Key('plan-held-STARTS_HELD')), findsOneWidget);
    expect(find.byKey(const Key('plan-held-hold-e-1')), findsOneWidget);
    final open = find.byKey(const Key('plan-held-open-machine'));
    expect(open, findsOneWidget);

    await tester.ensureVisible(open);
    await tester.tap(open);
    await World.settle(tester);

    // The page of the machine whose planner holds the plan, where the hold is lifted: the board is left for it.
    expect(World.shell.place.section, Section.machine);
    expect(World.shell.place.machine?.name, 'this machine', reason: 'this computer\'s planner holds the plan');
    expect(find.byKey(const Key('plan-held-line')), findsNothing);
    expect(find.byKey(const Key('plan-held-not-opened')), findsNothing);
  });

  // Harm: a hold only the host lifts offers a way that cannot lift it.
  testWidgets('a plan held only by the host offers no way to lift it here', (tester) async {
    await onTheBoard(
      tester,
      heldBy([
        {
          'kind': 'host',
          'id': 'h-1',
          'liftable': false,
          'by': 'host:porelo-host',
          'reasons': ['lock'],
        },
      ]),
    );

    expect(find.byKey(const Key('plan-held-hold-h-1')), findsOneWidget);
    expect(find.byKey(const Key('plan-held-open-machine')), findsNothing);
    expect(find.byKey(const Key('plan-held-lift-where')), findsNothing);
  });

  // Harm: a plan that runs is shown as held.
  testWidgets('a plan that is not held shows no held line', (tester) async {
    await onTheBoard(tester, {'runs': <Object>[], 'needsYou': <Object>[]});

    expect(find.byKey(const Key('plan-held-line')), findsNothing);
  });

  // Harm: the held line on another machine's board opens the current machine's page, or none, and the person lifts
  // a hold on a machine that holds nothing, while the plan they look at stays held.
  testWidgets('the held line on another machine\'s board opens that machine\'s page', (tester) async {
    await World.startBackend(World.work);
    // This window hosts no other machine, so it reaches elsewhere's planner only through the planners in memory.
    World.othersInMemory = true;
    await World.startApp(tester);
    final first = World.machines.current;
    World.elsewhere.theProjectsItHas = [
      Project.from({'name': 'checkout'}),
    ];
    // Held whichever of elsewhere's projects its board shows: checkout, or shared, the project of its running task.
    for (final project in ['checkout', 'shared']) {
      World.planningOn(World.elsewhere).projectWork[project] = heldBy([
        {'kind': 'emergency', 'id': 'e-1', 'liftable': true, 'since': '2026-12-10T19:08:02Z', 'by': 'person:socket'},
      ]);
    }
    await World.machines.add(const Machine(name: 'elsewhere', socketPath: '/unused'));
    await World.settle(tester);
    World.shell.toggleFold(ShellPlace.machineKey('elsewhere'));
    await World.settle(tester);
    final board = find.byWidgetPredicate(
      (widget) => switch (widget.key) {
        ValueKey<String>(:final value) =>
          value.startsWith('rail block planning =elsewhere ') && value.endsWith(Uri.encodeComponent('?view=board')),
        _ => false,
      },
    );
    expect(board, findsOneWidget, reason: 'the board under elsewhere');
    await tester.ensureVisible(board);
    await tester.tap(board);
    await World.settle(tester);
    final fold = find.byKey(const ValueKey<String>('explanation-fold block planning'));
    if (fold.evaluate().isNotEmpty) {
      await tester.tap(fold);
      await World.settle(tester);
    }

    expect(World.shell.place.blockPlace?.machine, 'elsewhere', reason: 'elsewhere\'s board is open');
    expect(find.byKey(const Key('plan-held-line')), findsOneWidget, reason: 'elsewhere\'s plan is held');
    final open = find.byKey(const Key('plan-held-open-machine'));
    expect(open, findsOneWidget, reason: 'the way to elsewhere\'s page is offered');
    // Otherwise the current machine's page would be elsewhere's too, and the test could not tell the two apart.
    expect(World.machines.current.name, first.name, reason: 'another machine is current when Lift is pressed');
    expect(first.name, isNot('elsewhere'));
    // The current machine's boards come from the block's own planner, never from one handed for another machine.
    expect(World.planningOthersAsked, isNot(contains(first.name)));
    expect(World.planningOthersAsked, contains('elsewhere'));
    await tester.ensureVisible(open);
    await tester.tap(open);
    await World.settle(tester);

    expect(World.shell.place.section, Section.machine);
    expect(World.shell.place.machine?.name, 'elsewhere', reason: 'the board\'s own machine holds the plan');
  });
}
