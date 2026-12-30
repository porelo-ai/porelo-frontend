import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/src/ui/start_work_view.dart';

import '../features/step/i_start_work_in_this_project.dart';
import '../features/support/world.dart';

void main() {
  // Harm: a dismissed or cleared selection sends an agent override nobody intended to run.
  testWidgets('the start form can return the agent choice to the machine and Esc preserves it', (tester) async {
    await World.startBackend([]);
    await World.startApp(tester);
    World.machines.fleet.selectProject('checkout');
    await iStartWorkInThisProject(tester);
    await World.toStartStep(tester, StartPage.task);
    final field = find.byKey(const Key('start-agent'));

    Future<void> dismissList() async {
      await tester.tap(field);
      await World.settle(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await World.settle(tester);
      expect(find.byType(StartWorkDialog), findsOneWidget, reason: 'Esc closes only the agent list');
    }

    await dismissList();
    expect(World.starting.agent, isNull, reason: 'Esc must not pick the highlighted agent');
    expect(
      find.descendant(of: field, matching: find.text('The machine chooses')).hitTestable(),
      findsOneWidget,
      reason: 'the closed field must show who chooses when no agent was picked',
    );

    await tester.tap(field);
    await World.settle(tester);
    await tester.tap(find.byKey(const ValueKey<String>('start-agent-choice other-agent')));
    await World.settle(tester);
    expect(World.starting.agent, 'other-agent');
    await dismissList();
    expect(World.starting.agent, 'other-agent', reason: 'Esc must preserve an explicit choice too');

    await tester.tap(field);
    await World.settle(tester);
    await tester.tap(find.text('The machine chooses').last);
    await World.settle(tester);
    expect(World.starting.agent, isNull, reason: 'the machine choice must clear the override');
    expect(find.descendant(of: field, matching: find.text('The machine chooses')).hitTestable(), findsOneWidget);
    expect(
      tester.widget<ButtonStyleButton>(find.byKey(const Key('wizard-next'))).onPressed,
      isNotNull,
      reason: 'returning the choice must allow the machine-selected start',
    );

    await World.pressStart(tester);
    expect(World.backend.starts, hasLength(1));
    expect(World.backend.starts.single.agent, isNull, reason: 'the machine must receive no agent override');
    await World.backend.launch.close();
    await World.settle(tester);
  });

  // Harm: after a step the keys reach the window behind the dialog, so Escape does nothing here and others act there.
  testWidgets('the keyboard stays in the dialog from step to step, so Escape still asks to leave', (tester) async {
    await World.startBackend([]);
    await World.startApp(tester);
    World.machines.fleet.selectProject('checkout');
    await iStartWorkInThisProject(tester);
    await World.toStartStep(tester, StartPage.repository);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await World.settle(tester);

    await World.confirmLeaving(tester);
    expect(find.byType(StartWorkDialog), findsNothing, reason: 'Escape leaves from the second step too');
  });
}
