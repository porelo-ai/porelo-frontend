import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';

import 'package:porelo_frontend/src/app/shell_model.dart' show Section;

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
}
