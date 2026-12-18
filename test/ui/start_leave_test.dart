import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/ui/start_work_view.dart';

import '../features/step/i_press_the_start_tile.dart';
import '../features/step/i_select_the_project.dart';
import '../features/step/i_start_work_in_default_on.dart';
import '../features/step/i_start_work_in_this_project.dart';
import '../features/step/reading_the_agents_is_slow.dart';
import '../features/step/the_machine_has_answered.dart';
import '../features/step/the_machine_has_the_project_default.dart';
import '../features/step/the_project_has_the_repositories.dart';
import '../features/support/world.dart';

Future<void> _opened(WidgetTester tester) async {
  await World.startBackend(World.work);
  await World.startApp(tester);
  // One repository to work in: the machine's answers fill in the repository, the name, the agent and the model.
  await theProjectHasTheRepositories(tester, 'checkout', 'checkout, payments-api');
  World.fleet.selectProject('checkout');
  await iStartWorkInThisProject(tester);
}

Future<void> _pressLeave(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('wizard-leave')));
  await World.settle(tester);
}

void main() {
  // Harm: a person who gave nothing is warned that values of theirs are dropped, and looks for what they typed.
  testWidgets('leaving asks nothing about what the machine filled in', (tester) async {
    await _opened(tester);
    expect(World.starting.repository, 'payments-api', reason: 'filled in after the dialog opened');
    await _pressLeave(tester);
    expect(find.byKey(const Key('wizard-confirm-leave')), findsNothing);
    expect(find.byType(StartWorkDialog), findsNothing);
  });

  // Harm: the same, where the answers come only after the form stood open.
  testWidgets('leaving asks nothing about what a slow machine filled in', (tester) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    World.fleet.selectProject('checkout');
    await readingTheAgentsIsSlow(tester);
    await iStartWorkInThisProject(tester);
    final before = World.starting.agentToRun;
    await theMachineHasAnswered(tester);
    expect(World.starting.agentToRun, isNot(before), reason: 'the answer changed what the review says');
    await _pressLeave(tester);
    expect(find.byKey(const Key('wizard-confirm-leave')), findsNothing);
    expect(find.byType(StartWorkDialog), findsNothing);
  });

  // Harm: a press on Leave drops a typed prompt without a word.
  testWidgets('leaving asks first once the person gave something, and staying keeps it', (tester) async {
    await _opened(tester);
    await tester.enterText(find.byKey(const Key('start-name')), 'schema-work');
    await World.settle(tester);
    await _pressLeave(tester);
    await tester.tap(find.byKey(const Key('wizard-stay')));
    await World.settle(tester);
    expect(tester.widget<TextField>(find.byKey(const Key('start-name'))).controller!.text, 'schema-work');
    await World.leaveTheStart(tester);
    expect(find.byType(StartWorkDialog), findsNothing);
    expect(World.backend.starts, isEmpty);
  });

  // Harm: what was given to one start makes leaving the next one ask.
  testWidgets('a form opened again starts with nothing given', (tester) async {
    await _opened(tester);
    await tester.enterText(find.byKey(const Key('start-name')), 'schema-work');
    await World.settle(tester);
    await World.leaveTheStart(tester);
    await iStartWorkInThisProject(tester);
    await _pressLeave(tester);
    expect(find.byType(StartWorkDialog), findsNothing);
  });

  // Harm: a person who only named the repository the form opens on is warned that values of theirs are dropped.
  testWidgets('leaving asks nothing about the repository the form was opened on', (tester) async {
    await World.startBackend(World.work);
    await theMachineHasTheProjectDefault(tester);
    await World.startApp(tester);
    await iSelectTheProject(tester, 'default');
    await iPressTheStartTile(tester);
    await iStartWorkInDefaultOn(tester, 'git@example.org:acme/tools.git');
    expect(World.starting.repository, 'tools');
    await _pressLeave(tester);
    expect(find.byKey(const Key('wizard-confirm-leave')), findsNothing);
    expect(find.byType(StartWorkDialog), findsNothing);
  });

  // Harm: the same, where the form opens on several repositories of the person's forges.
  testWidgets('leaving asks nothing about the way the form was opened on', (tester) async {
    await World.startBackend(World.work);
    await theMachineHasTheProjectDefault(tester);
    await World.startApp(tester);
    await iSelectTheProject(tester, 'default');
    await iPressTheStartTile(tester);
    await tester.tap(find.byKey(const Key('default-several')));
    await World.settle(tester);
    expect(find.byType(StartWorkDialog), findsOneWidget);
    await _pressLeave(tester);
    expect(find.byKey(const Key('wizard-confirm-leave')), findsNothing);
    expect(find.byType(StartWorkDialog), findsNothing);
  });
}
