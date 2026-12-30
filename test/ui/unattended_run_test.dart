import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/commands.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart' show StartRefused;
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/unattended_run.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/ui/operations.dart';
import 'package:porelo_frontend/src/ui/start_work_view.dart';

import '../features/step/i_choose_from_the_menu_of_the_tile.dart';
import '../features/step/i_start_work_in_this_project.dart';
import '../features/support/world.dart';
import '../support/said.dart';

Task _task({
  String activity = 'WORKING',
  bool running = true,
  int? inbox = 0,
  String prompt = 'Check the change',
  String? repository,
}) => Task.from(
  said(contract.Task.fromJson, {
    'name': 'porelo-checkout-check',
    'task': 'check',
    'project': 'checkout',
    'repository': ?repository,
    'agent': 'other-agent',
    'mode': 'UNATTENDED',
    'prompt': prompt,
    'running': running,
    // As the machine lists an ended run too while its container is up.
    'startAction': 'RUNNING',
    'helpers': 2,
    'activity': activity,
    'inboxWaiting': ?inbox,
  }),
);

Future<void> _start(WidgetTester tester) async {
  await World.startBackend([]);
  await World.startApp(tester);
  World.machines.fleet.selectProject('checkout');
  await iStartWorkInThisProject(tester);
  await World.toStartStep(tester, StartPage.task);
  World.starting
    ..chooseAgent('other-agent')
    ..chooseMode(Mode.unattended);
  await tester.enterText(find.byKey(const Key('start-name')), 'check');
  await tester.enterText(find.byKey(const Key('start-prompt')), 'Check the change');
  await World.settle(tester);
  await World.pressStart(tester);
  expect(World.backend.starts, hasLength(1), reason: 'the fixture must actually launch work');
}

void main() {
  // Harm: a finished or resting agent is described as working now, or an unreported task as running.
  for (final (activity, running, words, state) in const [
    ('DONE', true, 'The run is finished: its agent said its work is done.', 'Done'),
    ('ENDED', true, 'The run is finished: its agent ended.', 'Ended'),
    ('DEAD', true, 'The run is finished: its task is stopped.', 'Stopped'),
    ('WORKING', false, 'The run is finished: its task is stopped.', 'Working'),
    ('WAITING', true, 'The task runs', 'Waiting for clearance'),
    ('IDLE', true, 'The task runs', 'Resting'),
    ('AT_REST', true, 'The task runs', 'At rest'),
    ('WORKING', true, 'The task runs; the agent works now', 'Working'),
    ('UNKNOWN', true, 'The task runs; the agent works now', 'UNKNOWN'),
  ]) {
    testWidgets('the run describes $activity with its task running $running', (tester) async {
      await _start(tester);
      World.backend.publish([_task(activity: activity, running: running)]);
      await World.backend.launch.close();
      await World.settle(tester);

      expect(find.text(words), findsOneWidget);
      expect(find.text(state), findsOneWidget);
      if (words.startsWith('The run is finished')) {
        expect(find.textContaining('The task runs'), findsNothing);
      }
      if ((activity != 'WORKING' && activity != 'UNKNOWN') || !running) {
        expect(find.textContaining('works now'), findsNothing);
      }
    });
  }

  testWidgets('a run whose machine has not listed its task says so', (tester) async {
    await _start(tester);
    await World.backend.launch.close();
    await World.settle(tester);

    expect(find.text('Its machine has not reported the task yet.'), findsOneWidget);
    expect(find.textContaining('The task runs'), findsNothing);
    expect(find.textContaining('works now'), findsNothing);
  });

  // Harm: an online task works on an entry of its own, and its run is said not to be reported, since its repository is
  // not the one the start named.
  testWidgets('a run is followed though its task names another repository than the start', (tester) async {
    await _start(tester);
    World.backend.publish([_task(repository: 'checkout-online')]);
    await World.backend.launch.close();
    await World.settle(tester);

    expect(find.text('Its machine has not reported the task yet.'), findsNothing);
    expect(find.text('The task runs; the agent works now'), findsOneWidget);
  });

  // Harm: leaving the start output interrupts work by canceling its start or stopping its task.
  testWidgets('leaving a completed unattended start keeps its work running', (tester) async {
    await _start(tester);
    var canceled = 0;
    World.backend.launch.onCancel = () => canceled++;
    expect(find.byKey(const Key('leave-run')), findsNothing, reason: 'Leave belongs after the start');
    World.backend.publish([_task()]);
    await World.backend.launch.close();
    await World.settle(tester);
    final canceledAtEnd = canceled;

    expect(find.byKey(const Key('leave-run')), findsOneWidget, reason: 'the completed start needs a way out');
    await tester.tap(find.byKey(const Key('leave-run')));
    await World.settle(tester);

    expect(find.byType(OperationOutputView), findsNothing, reason: 'Leave must close the view');
    expect(World.shell.opened, isA<NothingOpened>());
    expect(canceled, canceledAtEnd, reason: 'Leave must not cancel the start subscription');
    expect(World.operations.latest!.failed, isFalse, reason: 'the completed start must remain successful');
    expect(World.backend.starts, hasLength(1), reason: 'Leave must not launch another run');
    expect(World.backend.stops, isEmpty, reason: 'Leave must not stop any task');
    expect(World.backend.tasksNow.single.running, isTrue, reason: 'the work must carry on');
  });

  // Harm: a run watched while its machine reconnected kept reading the fleet that was let go, and showed the task as it
  // stood before the reconnect however it went on.
  testWidgets('a run follows its machine through a reconnect', (tester) async {
    await _start(tester);
    World.backend.publish([_task()]);
    await World.backend.launch.close();
    await World.settle(tester);
    World.elsewhere.publish([_task()]);
    await World.machines.add(const Machine(name: 'elsewhere', socketPath: '/tmp/world-elsewhere.sock'));
    await World.settle(tester);
    final run = UnattendedRun(
      machine: World.machines.all.singleWhere((each) => each.name == 'elsewhere'),
      machines: World.machines,
      project: 'checkout',
      named: 'check',
      operation: World.operations.latest!,
      operations: World.operations,
    );
    addTearDown(run.dispose);
    run.follow();
    await World.settle(tester);
    expect(run.task?.activity.name, 'WORKING', reason: 'the run reads the task as its machine reports it');

    await World.machines.disconnect(run.machine);
    await World.settle(tester);
    await World.machines.reconnect(World.machines.all.singleWhere((each) => each.name == 'elsewhere'));
    await World.settle(tester);
    World.elsewhere.publish([_task(activity: 'ENDED')]);
    await World.settle(tester);

    expect(run.task?.activity.name, 'ENDED', reason: 'the run reads the fleet that watches its machine now');
  });

  // Harm: a grey Start again whose reason only a hover can find.
  testWidgets('a restart that cannot be asked says why in words', (tester) async {
    await _start(tester);
    World.backend.publish([_task(inbox: 2)]);
    await World.backend.launch.close();
    await World.settle(tester);
    World.backend.publish([_task(activity: 'ENDED', inbox: 2)]);
    await World.settle(tester);
    final run = UnattendedRun(
      machine: World.machines.current,
      machines: World.machines,
      project: 'checkout',
      named: 'check',
      operation: World.operations.latest!,
      operations: World.operations,
    );
    addTearDown(run.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OperationOutputView(
            operation: World.operations.latest!,
            onBack: () {},
            onClose: () {},
            run: run,
            restart: restartRunCommand(task: run.task, again: () {}, unavailable: 'the machine is not answering'),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byKey(const Key('restart-run')), findsOneWidget);
    expect(find.byKey(const Key('restart-run-why')), findsOneWidget);
  });

  // Harm: the person is asked anew for what the task holds, another task is made of it, or it starts on the machine
  // selected meanwhile.
  testWidgets('a finished run starts again at once, on its own machine, by its name alone', (tester) async {
    await _start(tester);
    final original = World.machines.current;
    World.backend.publish([_task(inbox: 2)]);
    await World.backend.launch.close();
    await World.settle(tester);
    expect(find.byKey(const Key('restart-run')), findsNothing, reason: 'a working task must not be restarted');
    World.backend.publish([_task(activity: 'ENDED')]);
    await World.settle(tester);
    expect(find.byKey(const Key('restart-run')), findsNothing, reason: 'no waiting messages means no restart offer');
    World.backend.publish([_task(activity: 'ENDED', inbox: null)]);
    await World.settle(tester);
    expect(find.byKey(const Key('restart-run')), findsNothing, reason: 'an older daemon reports no inbox count');
    World.backend.publish([_task(activity: 'ENDED', inbox: 2)]);
    await World.settle(tester);

    World.elsewhere = FakeBackend([_task(activity: 'ENDED', inbox: 9)])..nodeId = 'another-user';
    addTearDown(World.elsewhere.stop);
    await World.machines.add(Machine(name: 'elsewhere', socketPath: original.socketPath));
    World.machines.select(World.machines.all.last);
    World.machines.fleet.selectProject('billing');
    await World.settle(tester);
    expect(find.byKey(const Key('restart-run')), findsOneWidget, reason: 'the watched task has waiting messages');
    await tester.tap(find.byKey(const Key('restart-run')));
    await World.settle(tester);

    expect(find.byType(StartWorkDialog), findsNothing, reason: 'nothing is asked of a task that exists');
    expect(World.backend.starts, hasLength(2));
    expect(World.backend.starts.last, (
      task: 'check',
      project: 'checkout',
      agent: null,
      mode: null,
      prompt: null,
      repository: null,
    ));
    expect(World.backend.startedModels.last, isNull);
    expect(World.backend.startedMinutes.last, isNull);
    expect(World.backend.startedWith.last, isEmpty);
    expect(World.backend.startedSources.last, isNull);
    expect(World.elsewhere.starts, isEmpty);
    expect(World.shell.opened, isA<OperationOpened>().having((each) => each.id, 'id', World.operations.latest!.id));
    expect(World.operations.latest!.running, isTrue, reason: 'the machine answers once the run is over');

    World.backend.publish([_task()]);
    await World.backend.launch.close();
    await World.settle(tester);
    expect(find.text('check · checkout · ${original.name}'), findsOneWidget, reason: 'the page shows this task');
    expect(find.text('Working'), findsOneWidget);
  });

  // Harm: the person believes the agent reads their message, while the machine refused the start.
  testWidgets('a refused start again is said in words, and the messages keep waiting', (tester) async {
    await _start(tester);
    World.backend.publish([_task(activity: 'ENDED', inbox: 2)]);
    await World.backend.launch.close();
    await World.settle(tester);
    await tester.tap(find.byKey(const Key('restart-run')));
    await World.settle(tester);
    World.backend.launch.addError(const StartRefused(StartAction.needsVault));
    await World.backend.launch.close();
    await World.settle(tester);
    expect(find.textContaining('The vault is locked'), findsWidgets);
    expect(World.machines.fleet.tasks.single.inboxWaiting, 2);
  });

  // Harm: a message to a finished run is never read, as the machine's list says it is running and the window offers no
  // way to start it.
  testWidgets('a finished run whose container is up starts again from its menu, on the page of its run', (
    tester,
  ) async {
    await World.startBackend([_task(activity: 'ENDED', inbox: 1)]);
    await World.startApp(tester);
    World.shell.goTo(Section.work);
    await World.settle(tester);
    await iChooseFromTheMenuOfTheTile(tester, 'Start it again', 'porelo-checkout-check');
    expect(World.backend.starts.map((each) => (each.project, each.task, each.mode, each.prompt)), [
      ('checkout', 'check', null, null),
    ]);
    expect(World.operations.latest!.running, isTrue);
    expect(find.byType(OperationOutputView), findsOneWidget, reason: 'the page of the run, while the start still runs');
    await World.backend.launch.close();
    await World.settle(tester);
  });

  // Harm: a second run is started beside one that works, or an ended one cannot be started at all.
  test('only an unattended task whose agent has ended starts again while its container is up', () {
    expect(whyNotStart(_task()), 'it is already running');
    expect(whyNotStart(_task(activity: 'ENDED')), isNull);
    final byHand = Task.from(
      said(contract.Task.fromJson, const {
        'name': 'c',
        'project': 'checkout',
        'task': 'shell',
        'mode': 'AGENT',
        'running': true,
        'activity': 'ENDED',
        'startAction': 'RUNNING',
      }),
    );
    expect(whyNotStart(byHand), 'it is already running');
  });
}
