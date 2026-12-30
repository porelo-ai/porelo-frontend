// Linux only: planning is opened on this computer, and on Windows this computer is a WSL distribution there, which this fleet does not list.
@Tags(<String>['linux'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_planning/porelo_planning.dart';
import 'package:porelo_planning/src/plans.dart' show PlanningRefusal;

import '../features/step/a_backend_with_planning_details.dart';
import '../features/support/planning.dart';
import '../features/support/world.dart';

/// A save made in the window whose answer is lost on the way back.
void main() {
  const title = 'Keep the cart over a restart';

  int held() => [
    for (final story in planningMaps(World.planning.board('checkout'), 'stories'))
      if (story['issues'] is List) ...planningMaps(story, 'issues'),
    ...planningMaps(World.planning.board('checkout'), 'issues'),
  ].where((issue) => issue['title'] == title).length;

  final create = find.byKey(const Key('new-issue-create'));

  /// Fills the form of a new issue on the board and presses its button, with the planner's answer lost.
  Future<void> createWithLostAnswer(WidgetTester tester) async {
    World.openBoard(const BoardPlace(project: 'checkout'));
    await World.settle(tester);
    await tester.tap(planningElement('board-menu'));
    await World.settle(tester);
    await tester.tap(planningElement('new-issue'));
    await World.settle(tester);
    await tester.tap(find.byKey(const Key('new-issue-repository')));
    await World.settle(tester);
    await tester.tap(find.byType(DropdownMenuItem<String>).last);
    await World.settle(tester);
    await tester.enterText(find.byKey(const Key('new-issue-title')), title);
    await tester.enterText(find.byKey(const Key('new-issue-must-be-true')), 'The cart is whole after a restart.');
    await World.settle(tester);

    World.planning.losesNextAnswer = true;
    await tester.tap(create);
    await World.settle(tester);
    expect(World.planning.losesNextAnswer, isFalse, reason: 'the planner was asked and its answer lost');
    expect(held(), 1);
  }

  // Harm: the person sends a new issue again because its answer was lost, and the tracker holds it twice.
  testWidgets('an issue sent again after its answer was lost is made once', (tester) async {
    await aBackendWithPlanningDetails(tester);
    await World.startApp(tester);
    // The look-up fails too, so the form stands with the save's key kept, and the person presses again.
    World.planning.saveReadFailure = const PlanningRefusal('Http500', {}, 'the planner failed');
    await createWithLostAnswer(tester);
    expect(create, findsOneWidget);

    await tester.tap(create);
    await World.settle(tester);
    expect(create, findsNothing, reason: 'the save is shown as made');
    expect(held(), 1);
    expect(tester.takeException(), isNull);
  });

  // Harm: a save that stands is shown as failed, and the person makes it a second time in other words.
  testWidgets('an issue whose answer was lost is shown as made without a second press', (tester) async {
    await aBackendWithPlanningDetails(tester);
    await World.startApp(tester);
    await createWithLostAnswer(tester);
    expect(create, findsNothing, reason: 'the save is shown as made');
    expect(held(), 1);
    expect(tester.takeException(), isNull);
  });
}
