import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';

import '../features/support/world.dart';
import '../support/said.dart' as answers;

Task _after(String name, String? state, {bool running = false, String why = '', String project = 'checkout'}) =>
    Task.from(
      answers.said(contract.Task.fromJson, <String, dynamic>{
        'name': name,
        'task': name.replaceFirst('porelo-$project-', ''),
        'project': project,
        'securityClass': 'guarded',
        'state': running ? 'Up 4 minutes' : 'Exited (0) 12 minutes ago',
        'running': running,
        'helpers': running ? 2 : 0,
        'clearance': 'prompt',
        'mode': 'UNATTENDED',
        'prompt': 'Bring the schema up to date',
        'agent': 'an-agent',
        'afterRestart': ?state,
        if (why.isNotEmpty) 'afterRestartWhy': why,
      }),
    );

Future<void> _needs(WidgetTester tester) async {
  World.shell.goTo(Section.attention);
  await World.settle(tester);
}

/// The row among those that still need the person; once the task runs or is gone it stands under *Recently resolved*.
Finder _row(String task) => find.descendant(
  of: find.byKey(const Key('open-attention')),
  matching: find.byKey(ValueKey('attention-row after restart ${World.machines.current.name}/$task')),
);

void main() {
  // Harm: a task that could not come back is lost: nothing says it is down or why, and nobody starts it again.
  testWidgets('a task that did not come back has a row in Needs you with its reason', (tester) async {
    await World.startBackend([_after('porelo-checkout-a', 'NOT_BACK', why: 'its container is gone')]);
    await World.startApp(tester);
    await _needs(tester);
    expect(_row('porelo-checkout-a'), findsOneWidget);
    expect(find.textContaining('its container is gone'), findsWidgets);
  });

  // Harm: a task a person drove waits to be opened and nothing says so.
  testWidgets('a task left for the person has a row that waits to be opened', (tester) async {
    await World.startBackend([_after('porelo-checkout-a', 'PERSON')]);
    await World.startApp(tester);
    await _needs(tester);
    expect(_row('porelo-checkout-a'), findsOneWidget);
    expect(find.textContaining('waits to be opened'), findsWidgets);
  });

  // Harm: Needs you fills with rows for work that is only waiting for something that comes by itself.
  testWidgets('held, waiting and back tasks have no row of their own', (tester) async {
    await World.startBackend([
      _after('porelo-checkout-h', 'HELD'),
      _after('porelo-checkout-w', 'WAITING', why: 'the vault to be unlocked'),
      _after('porelo-checkout-b', 'BACK', running: true),
    ]);
    await World.startApp(tester);
    await _needs(tester);
    for (final task in ['porelo-checkout-h', 'porelo-checkout-w', 'porelo-checkout-b']) {
      expect(_row(task), findsNothing, reason: task);
    }
  });

  // Harm: a task that runs again is still in Needs you.
  testWidgets('the row goes once the task runs or is removed', (tester) async {
    await World.startBackend([_after('porelo-checkout-a', 'NOT_BACK', why: 'gone')]);
    await World.startApp(tester);
    await _needs(tester);
    expect(_row('porelo-checkout-a'), findsOneWidget);
    World.backend.publish([_after('porelo-checkout-a', 'NOT_BACK', running: true, why: 'gone')]);
    await World.settle(tester);
    expect(_row('porelo-checkout-a'), findsNothing);
    World.backend.publish([_after('porelo-checkout-a', 'NOT_BACK', why: 'gone')]);
    await World.settle(tester);
    expect(_row('porelo-checkout-a'), findsOneWidget);
    World.backend.publish(const []);
    await World.settle(tester);
    expect(_row('porelo-checkout-a'), findsNothing);
  });

  // Harm: the task's own row says nothing of what the restart did to it.
  testWidgets('the task\'s row says what became of it, each state in its words, and BACK says nothing', (tester) async {
    await World.startBackend([
      _after('porelo-checkout-h', 'HELD'),
      _after('porelo-checkout-w', 'WAITING', why: 'the vault to be unlocked'),
      _after('porelo-checkout-n', 'NOT_BACK', why: 'its container is gone'),
      _after('porelo-checkout-p', 'PERSON'),
      _after('porelo-checkout-b', 'BACK', running: true),
      _after('porelo-checkout-x', 'SOMETHING_NEW'),
    ]);
    await World.startApp(tester);
    World.shell.goTo(Section.work);
    await World.settle(tester);
    String said(String task) => find
        .descendant(
          of: find.byKey(ValueKey('tile ${World.machines.current.name} $task')),
          matching: find.byKey(const Key('tile-after-restart')),
        )
        .evaluate()
        .map((each) => (each.widget as Text).data)
        .join();
    expect(said('porelo-checkout-h'), contains('waits for Go on'));
    expect(said('porelo-checkout-w'), allOf(contains('the vault to be unlocked'), contains('by itself')));
    expect(said('porelo-checkout-n'), contains('its container is gone'));
    expect(said('porelo-checkout-p'), contains('waits to be opened'));
    expect(said('porelo-checkout-b'), isEmpty);
    expect(said('porelo-checkout-x'), contains('SOMETHING_NEW'));
  });
}
