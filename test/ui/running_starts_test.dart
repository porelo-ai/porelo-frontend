import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';

import '../features/support/world.dart';

/// The starts among the tasks: how far one is, what one waits for or failed for, and the way to its terminal.
void main() {
  RunningStart start({
    String id = 's-1',
    String task = 'schema',
    String callerKey = '',
    String? container,
    bool failed = false,
    String? refusal,
    Map<String, Object?> parameters = const {},
    List<String> detail = const [],
  }) => RunningStart(
    id: id,
    project: 'checkout',
    task: task,
    display: task,
    agent: 'an-agent',
    mode: 'AGENT',
    callerKey: callerKey,
    container: container,
    failed: failed,
    step: const StartStep(step: 'CHECKOUT', state: 'STARTED', text: 'fetching', waitingOn: '', cause: ''),
    done: failed ? null : 14,
    of: failed ? null : 24,
    progress: 0.5,
    secondsLeft: failed ? null : 118,
    refusal: refusal,
    parameters: parameters,
    detail: detail,
  );

  late BlockHost host;

  Future<void> window(WidgetTester tester, {List<Task> tasks = const [], bool blocks = false}) async {
    if (blocks) {
      World.makeBlocks = (hostOf) {
        host = hostOf('held');
        return const [];
      };
    }
    await World.startBackend(tasks);
    await World.startApp(tester);
    World.shell.goTo(Section.work);
    await World.settle(tester);
  }

  Future<void> says(WidgetTester tester, List<RunningStart> starts, {List<Task>? tasks}) async {
    World.backend.sayStarts(starts, tasks: tasks);
    await World.settle(tester);
  }

  String subtitle(WidgetTester tester) => tester.widget<Text>(find.byKey(const Key('work-list-subtitle'))).data!;
  Finder terminalOf(String name) => find.byKey(ValueKey<String>('tile-open-terminal $name'));

  testWidgets('a start has its row from its machine, whoever began it, and Stop ends that very one', (tester) async {
    await window(tester);
    await says(tester, [start(), start(id: 's-2', task: 'other')]);
    expect(find.textContaining('getting the repositories, 14 of 24 · about 2 minutes left'), findsNWidgets(2));
    expect(
      tester.widget<LinearProgressIndicator>(find.byKey(const ValueKey<String>('start-progress start s-2'))).value,
      0.5,
    );
    expect(subtitle(tester), endsWith('· 2 starting'));

    await tester.tap(find.byKey(const ValueKey<String>('start-stop start s-2')));
    await World.settle(tester);
    expect(World.backend.startsStopped, ['s-2']);
    expect(find.byKey(const ValueKey<String>('start-state start s-1')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('start-state start s-2')), findsNothing);
  });

  // Harm: a terminal opened in a container whose agent is not up yet starts another session in it.
  testWidgets('a task whose container is up offers no terminal until its start is over, then is Ready until opened', (
    tester,
  ) async {
    const name = 'porelo-checkout-schema';
    final up = World.aTask(name, 'checkout', mode: 'AGENT');
    await window(tester);
    await says(tester, [start(container: name)], tasks: [up]);
    expect(find.byKey(const ValueKey<String>('start-state start s-1')), findsOneWidget);
    expect(terminalOf(name), findsNothing);
    expect(World.sessions.current, isNull);

    await says(tester, const []);
    expect(find.text('Ready'), findsOneWidget);
    expect(subtitle(tester), endsWith('· 1 ready'));
    expect(World.sessions.current, isNull, reason: 'nothing opens by itself');

    await tester.tap(terminalOf(name));
    await World.settle(tester);
    expect(World.sessions.current?.task, name);
    await tester.tap(find.byKey(const Key('work-view-list')));
    await World.settle(tester);
    expect(find.text('Ready'), findsNothing);
    expect(terminalOf(name), findsOneWidget);
  });

  // Harm: the terminal a person opened is closed under them, and the agent they started never begins.
  testWidgets('a terminal opened while its task is still starting stays open, and is the only one', (tester) async {
    const name = 'porelo-checkout-schema';
    final up = World.aTask(name, 'checkout', mode: 'AGENT');
    await window(tester, blocks: true);
    await says(tester, [start(container: name)], tasks: [up]);

    host.openTerminal(
      BlockTask(machine: World.machines.current.name, project: 'checkout', name: name),
      startedNow: true,
    );
    await World.settle(tester);
    expect(World.terminals.single.closed, isFalse);

    // The machine says its tasks again, before the start is over and after.
    await says(
      tester,
      [start(container: name)],
      tasks: [World.aTask(name, 'checkout', mode: 'AGENT')],
    );
    expect(World.terminals.single.closed, isFalse, reason: 'its attach waits for the start');
    await says(tester, const [], tasks: [World.aTask(name, 'checkout', mode: 'AGENT')]);
    expect(World.terminals.single.closed, isFalse);
    expect(find.byKey(const Key('terminal')), findsOneWidget);
    expect(find.text('No terminal is open in it'), findsNothing);
  });

  // Harm: a page leads to an agent nobody opened yet, and the person reads that it has no terminal.
  for (final over in [true, false]) {
    final when = over ? 'that came up' : 'that still starts';
    testWidgets('a page opens the terminal of a task $when, though no session is there yet', (tester) async {
      const name = 'porelo-checkout-schema';
      await window(tester, blocks: true);
      // The first terminal is what begins the agent.
      World.backend.screens[name] = const Screen(of: '', lines: [], live: false);
      final tasks = [World.aTask(name, 'checkout', mode: 'AGENT')];
      await says(tester, [start(container: name)], tasks: tasks);
      if (over) await says(tester, const []);

      host.openTerminal(BlockTask(machine: World.machines.current.name, project: 'checkout', name: name));
      await World.settle(tester);
      await says(tester, const [], tasks: [World.aTask(name, 'checkout', mode: 'AGENT')]);
      expect(World.terminals.where((each) => !each.closed), hasLength(1));
      expect(World.terminals, hasLength(1), reason: 'the one opened first stays');
      expect(find.byKey(const Key('terminal')), findsOneWidget);
    });
  }

  // Harm: as above, by the tab; and work started again under the name of an ended one opens by itself.
  for (final code in [0, 1]) {
    testWidgets('the tab of a task never opened opens it, and its next start after $code waits for a press', (
      tester,
    ) async {
      const name = 'porelo-checkout-schema';
      Task up(String since) => World.aTask(name, 'checkout', mode: 'AGENT', since: since);
      await window(tester);
      World.backend.screens[name] = const Screen(of: '', lines: [], live: false);
      await says(tester, [start(container: name)], tasks: [up('2026-01-01T10:00:00Z')]);
      await says(tester, const []);
      await tester.tap(find.byKey(const Key('work-view-running')));
      await World.settle(tester);
      expect(World.terminals, isEmpty);

      Future<void> press() async {
        await tester.tap(find.byKey(ValueKey<String>('running-tab ${World.machines.current.name}/$name')));
        await World.settle(tester);
      }

      await press();
      expect(World.terminals.single.closed, isFalse);

      World.terminals.single.endsWith(code);
      await World.settle(tester);
      await press();
      expect(World.terminals, hasLength(1));
      await says(
        tester,
        [start(id: 's-2', container: name)],
        tasks: [up('2026-01-01T11:00:00Z')],
      );
      await says(tester, const []);
      expect(World.terminals, hasLength(1), reason: 'nothing opens by itself');
    });
  }

  // Harm: a person is sent into a task whose start failed or was stopped as if its agent were up.
  testWidgets('a start that was stopped or failed is never Ready', (tester) async {
    const name = 'porelo-checkout-schema';
    await window(tester);
    await says(tester, [start()]);
    await tester.tap(find.byKey(const ValueKey<String>('start-stop start s-1')));
    await World.settle(tester);
    expect(find.text('Ready'), findsNothing);
    // One that failed and left its container up: also once the machine forgets the failure.
    await says(
      tester,
      [start(container: name)],
      tasks: [World.aTask(name, 'checkout', mode: 'AGENT')],
    );
    await says(tester, [start(container: name, failed: true)]);
    await says(tester, const []);
    expect(terminalOf(name), findsOneWidget);
    expect(find.text('Ready'), findsNothing);
    await says(tester, const [], tasks: const []);
    await says(tester, [
      start(failed: true, detail: const ['The disk is full.']),
    ]);
    expect(
      find.textContaining('Its start failed: The disk is full. Free some space, then start it again.'),
      findsOneWidget,
    );
    expect(find.text('Needs you'), findsWidgets);
    expect(find.byKey(const ValueKey<String>('start-stop start s-1')), findsNothing);
  });

  // Harm: the machine's words on a repository or a hold are lost, and the person reads that nothing was said.
  testWidgets('a refusal with more than texts beside it keeps its words', (tester) async {
    await window(tester);
    await says(tester, [
      start(
        failed: true,
        refusal: 'StartsHeld',
        parameters: const {
          'holds': [
            {'kind': 'emergency', 'id': 'h-1', 'since': '2026-01-01T00:00:00Z'},
          ],
        },
      ),
    ]);
    expect(find.textContaining('an emergency stop holds back'), findsOneWidget);
  });

  // Harm: a task that stands is shown twice, or a person reads that nothing was started and starts it once more.
  testWidgets('a failed start that left its task is said on the row of that task', (tester) async {
    const name = 'porelo-checkout-schema';
    await window(tester);
    await says(
      tester,
      [
        start(container: name, failed: true, detail: const ['The agent ended.']),
      ],
      tasks: [World.aTask(name, 'checkout', mode: 'AGENT')],
    );
    expect(find.byKey(const Key('tile-start-failed')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('start-state start s-1')), findsNothing);

    await says(tester, [
      start(container: name, failed: true, refusal: 'SignInNeeded', parameters: const {'agent': 'an-agent'}),
    ]);
    expect(find.textContaining('An Agent is not signed in'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('tile-start-repair $name')));
    await World.settle(tester);
    expect(find.byKey(const Key('sign-in-dialog')), findsOneWidget);
  });

  // Harm: a token in the address of a repository stands on the page.
  testWidgets('a refusal shows no secret of an address, and its own words where it has no other', (tester) async {
    await window(tester);
    await says(tester, [
      start(failed: true, refusal: 'Odd', parameters: const {'detail': 'cannot read https://me:s3cret@example.org/a'}),
      start(id: 's-2', task: 'b', failed: true, refusal: 'Odd', detail: const ['The key is unknown.']),
    ]);
    expect(find.textContaining('example.org/a'), findsOneWidget);
    expect(find.textContaining('s3cret'), findsNothing);
    expect(find.textContaining('The key is unknown.'), findsOneWidget);
  });

  // Harm: a terminal takes the keyboard while the person types elsewhere on the page.
  testWidgets('work that comes up while the terminals are open opens none until the person presses', (tester) async {
    const name = 'porelo-checkout-schema';
    await window(tester);
    await says(
      tester,
      [start(container: name)],
      tasks: [World.aTask(name, 'checkout', mode: 'AGENT')],
    );
    await tester.tap(find.byKey(const Key('work-view-running')));
    await World.settle(tester);
    await says(tester, const []);
    expect(World.sessions.current, isNull);
    await tester.tap(find.byKey(const Key('running-open-terminal')));
    await World.settle(tester);
    expect(World.sessions.current?.task, name);
  });

  testWidgets('an agent that is not signed in is named, with the sign-in at the row', (tester) async {
    await window(tester);
    await says(tester, [
      start(failed: true, refusal: 'SignInNeeded', parameters: const {'agent': 'an-agent'}),
    ]);
    expect(find.textContaining('is not signed in on '), findsWidgets);
    await tester.tap(find.byKey(const ValueKey<String>('start-repair start s-1')));
    await World.settle(tester);
    expect(find.byKey(const Key('sign-in-dialog')), findsOneWidget);
  });

  testWidgets('a start a block holds back waits in the list until its machine lists the start of that key', (
    tester,
  ) async {
    await window(tester, blocks: true);
    final machine = World.machines.current.name;
    host.holdStarts(machine, const [
      BlockHeldStart(
        project: 'checkout',
        title: 'schema #898',
        agent: 'an-agent',
        callerKey: 'k-1',
        waitsFor: 'waits for a free place',
      ),
      BlockHeldStart(project: 'checkout', title: 'no key', waitsFor: 'waits for the one before'),
      BlockHeldStart(project: 'checkout', title: 'same key', callerKey: 'k-1', waitsFor: 'waits for its turn'),
      BlockHeldStart(
        project: 'checkout',
        title: 'signs in',
        agent: 'an-agent',
        agentLabel: 'The Agent',
        waitsFor: 'waits for the sign-in',
        signInNeeded: true,
      ),
    ]);
    await World.settle(tester);
    expect(find.textContaining('waits for a free place'), findsOneWidget);
    expect(find.text('Waiting'), findsNWidgets(3));
    expect(find.text('same key'), findsOneWidget);
    expect(find.textContaining(' · The Agent is not signed in on $machine'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);

    // One without a key is never taken for a start without one.
    await says(tester, [start(callerKey: 'k-1'), start(id: 's-2')]);
    expect(find.textContaining('waits for a free place'), findsNothing);
    expect(find.text('no key'), findsOneWidget);
  });
}
