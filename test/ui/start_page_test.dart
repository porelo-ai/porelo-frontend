import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart' show OperationFailed;
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/ui/setup_parts.dart';

import '../features/step/i_agree_to_recreate_it.dart';
import '../features/step/i_ask_to_recreate_the_selected_work.dart';
import '../features/step/i_choose_from_the_menu_of_the_tile.dart';
import '../features/step/i_choose_the_command.dart';
import '../features/step/i_open_the_last_operation.dart';
import '../features/step/i_select_the_work.dart';
import '../features/step/i_show_what_this_session_has_run.dart';
import '../features/step/i_start_work_in_this_project.dart';
import '../features/support/world.dart';
import '../support/said.dart';

/// How far a start is, as its page says it.
void main() {
  StartStep step(String name, String state, {String waitingOn = '', String cause = ''}) =>
      StartStep(step: name, state: state, text: 'The step $name', waitingOn: waitingOn, cause: cause);

  Future<void> starts(WidgetTester tester, {bool unattended = false}) async {
    await World.startBackend([]);
    await World.startApp(tester);
    World.machines.fleet.selectProject('checkout');
    await iStartWorkInThisProject(tester);
    await World.toStartStep(tester, StartPage.task);
    World.starting.chooseAgent('other-agent');
    if (unattended) World.starting.chooseMode(Mode.unattended);
    await World.settle(tester);
    await tester.enterText(find.byKey(const Key('start-name')), 'totals');
    if (unattended) await tester.enterText(find.byKey(const Key('start-prompt')), 'Check the totals');
    await World.settle(tester);
    await World.pressStart(tester);
    expect(World.backend.starts, hasLength(1), reason: 'the page of a start is what is read');
  }

  Future<void> says(WidgetTester tester, List<Object> events) async {
    events.forEach(World.backend.launch.add);
    await World.settle(tester);
  }

  /// The mark in the line of the step [name].
  Finder mark(String name, Finder shown) => find.descendant(
    of: find.ancestor(of: find.byKey(Key('start-step $name')), matching: find.byType(CheckLine)),
    matching: shown,
  );
  final spinner = find.byType(CircularProgressIndicator);
  final done = find.byIcon(Icons.check_circle_outline);
  final hourglass = find.byIcon(Icons.hourglass_empty);
  final notKnown = find.byIcon(Icons.help_outline);
  final fold = find.byKey(const Key('start-show-output'));
  final bar = find.byType(LongWork);

  // Harm: the person cannot tell how far a start is, or takes a step still going for one that is done.
  testWidgets('a start shows its steps with their marks, and its output folded', (tester) async {
    await starts(tester);
    await says(tester, [step('SOURCE', 'STARTED'), step('SOURCE', 'DONE'), step('CHECKS', 'STARTED'), 'a line']);

    expect(mark('SOURCE', done), findsOneWidget);
    expect(mark('CHECKS', spinner), findsOneWidget);
    expect(find.text('The step CHECKS…'), findsOneWidget, reason: 'what happens now');
    expect(bar, findsOneWidget);
    expect(fold, findsOneWidget);
    expect(find.text('a line'), findsNothing, reason: 'the output is folded');

    await tester.tap(fold);
    await World.settle(tester);
    expect(find.text('a line'), findsOneWidget);
  });

  // Harm: the image that is being built reads as waiting on something the person has to look for.
  testWidgets('building the image is at work, and any other wait names what is waited for', (tester) async {
    await starts(tester);
    await says(tester, [
      step('IMAGE', 'WAITING', waitingOn: 'podman build'),
      step('CONVERSATION', 'WAITING', waitingOn: 'the homeserver'),
    ]);

    expect(mark('IMAGE', spinner), findsOneWidget);
    expect(find.text('The step IMAGE'), findsOneWidget);
    expect(mark('CONVERSATION', hourglass), findsOneWidget);
    expect(find.text('The step CONVERSATION: waits on the homeserver'), findsOneWidget);
  });

  // Harm: a newest line printed while the output was folded is not what the person sees as they open it.
  testWidgets('the output opens at its newest line', (tester) async {
    await starts(tester);
    await says(tester, [for (var line = 1; line <= 200; line++) 'line $line']);
    await tester.tap(fold);
    await World.settle(tester);

    expect(find.text('line 200').hitTestable(), findsOneWidget);
    expect(find.text('line 1'), findsNothing);
  });

  // Harm: a start that failed hides why, or one of its steps still reads as at work.
  testWidgets('a failed start shows its reason and its output, and nothing at work', (tester) async {
    await starts(tester);
    await says(tester, [step('CHECKS', 'STARTED'), step('IMAGE', 'FAILED', cause: 'no space left'), 'the last line']);
    World.backend.launch.addError(const OperationFailed(1));
    await World.settle(tester);

    expect(mark('IMAGE', find.byIcon(Icons.error_outline)), findsOneWidget);
    expect(find.text('The step IMAGE: no space left'), findsOneWidget);
    expect(mark('CHECKS', notKnown), findsOneWidget, reason: 'it was left open');
    expect(bar, findsNothing);
    expect(find.text('the last line').hitTestable(), findsOneWidget, reason: 'the output is open');
  });

  // Harm: the bar goes on for the whole run of the agent, so a task that is up reads as still being started.
  testWidgets('the bar goes away once an unattended agent runs', (tester) async {
    await starts(tester, unattended: true);
    await says(tester, [step('HELPERS', 'STARTED')]);
    expect(bar, findsOneWidget);

    await says(tester, [step('HELPERS', 'DONE'), step('AGENT', 'STARTED')]);
    expect(mark('AGENT', spinner), findsOneWidget);
    expect(bar, findsNothing);
  });

  // Harm: a newer machine's state is swallowed, so a step reads as one the window knows.
  testWidgets('a step in a state the window does not know is shown with its name', (tester) async {
    await starts(tester);
    await says(tester, [step('IMAGE', 'FUTURE_STATE')]);

    expect(mark('IMAGE', notKnown), findsOneWidget);
    expect(find.text('The step IMAGE: FUTURE_STATE'), findsOneWidget);
  });

  // Harm: after a restart the person no longer sees at which step a start ended.
  testWidgets('a start read back from its record shows its steps too', (tester) async {
    await starts(tester);
    await says(tester, [step('SOURCE', 'DONE'), step('IMAGE', 'FAILED', cause: 'no space left'), 'the last line']);
    World.backend.launch.addError(const OperationFailed(1));
    await World.settle(tester);
    await World.restartApp(tester);
    await iShowWhatThisSessionHasRun(tester);
    await iOpenTheLastOperation(tester);

    expect(mark('SOURCE', done), findsOneWidget);
    expect(find.text('The step IMAGE: no space left'), findsOneWidget);
    expect(find.text('the last line').hitTestable(), findsOneWidget, reason: 'a failed start opens its output');
  });

  // Harm: a start pressed elsewhere than in the start form does not say how far it is.
  testWidgets('recreating a task shows the steps of its start too', (tester) async {
    await World.startBackend([World.aTask('porelo-checkout-shell', 'checkout')]);
    await World.startApp(tester);
    World.shell.goTo(Section.work);
    World.machines.fleet.selectProject('checkout');
    await World.settle(tester);
    await iSelectTheWork(tester, 'porelo-checkout-shell');
    await iAskToRecreateTheSelectedWork(tester);
    await iAgreeToRecreateIt(tester);
    await says(tester, [step('SOURCE', 'DONE')]);

    expect(mark('SOURCE', done), findsOneWidget);
    expect(fold, findsOneWidget);
  });

  // Harm: the same, for a run the person starts once more.
  testWidgets('starting a finished run again shows the steps of its start too', (tester) async {
    await World.startBackend([
      Task.from(
        said(contract.Task.fromJson, {
          'name': 'porelo-checkout-check',
          'task': 'check',
          'project': 'checkout',
          'agent': 'other-agent',
          'mode': 'UNATTENDED',
          'running': true,
          'startAction': 'RUNNING',
          'activity': 'ENDED',
        }),
      ),
    ]);
    await World.startApp(tester);
    World.shell.goTo(Section.work);
    await World.settle(tester);
    await iChooseFromTheMenuOfTheTile(tester, 'Start it again', 'porelo-checkout-check');
    await says(tester, [step('SOURCE', 'DONE')]);

    expect(mark('SOURCE', done), findsOneWidget);
    expect(fold, findsOneWidget);
  });

  // Harm: what another operation printed is hidden behind a fold, or a bar says that a task is being started.
  testWidgets('an operation that is no start shows its output at once', (tester) async {
    await World.startBackend([]);
    await World.startApp(tester);
    World.machines.fleet.selectProject('checkout');
    await iChooseTheCommand(tester, 'Show what this project would open, creating nothing');
    await says(tester, [step('SOURCE', 'STARTED'), 'a line']);

    expect(find.text('a line'), findsOneWidget);
    expect(find.text('The step SOURCE'), findsOneWidget);
    expect(fold, findsNothing);
    expect(bar, findsNothing);
  });
}
