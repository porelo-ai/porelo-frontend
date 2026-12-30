import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/start_work.dart';
import 'package:porelo_frontend/src/ui/start_work_view.dart';

import '../features/support/world.dart';

const _short = Readiness(
  ready: false,
  outcome: StartOutcome.memoryShort,
  agent: 'an-agent',
  provider: 'a-provider',
  credential: '',
  detail: 'you may use 10 GB, 9.5 GB are in use, 0.5 GB are free',
);

const _enough = Readiness(
  ready: true,
  outcome: StartOutcome.ready,
  agent: 'an-agent',
  provider: 'a-provider',
  credential: 'a-provider',
  detail: '',
);

Future<(StartWork, FakeBackend)> _open(WidgetTester tester, Mode mode) async {
  tester.view.physicalSize = const Size(1400, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final machine = FakeBackend(const <Task>[])..nextReadiness = _short;
  final starting = StartWork();
  addTearDown(starting.dispose);
  await starting.open(machine, machine.theProjectsItHas.first);
  starting
    ..chooseAgent('an-agent')
    ..chooseMode(mode);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: StartWorkDialog(starting: starting, onStart: () => true),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await World.toStartStep(tester, StartPage.task);
  return (starting, machine);
}

void main() {
  // Harm: a person looks for a credential nobody misses, while the machine only lacks memory.
  for (final mode in const [Mode.shell, Mode.agent, Mode.unattended]) {
    testWidgets('a machine short of memory is not said to miss a sign-in, in $mode', (tester) async {
      await _open(tester, mode);
      expect(find.byKey(const Key('not-ready')), findsOneWidget);
      expect(find.textContaining('authenticate'), findsNothing);
      expect(find.text(_short.detail), findsOneWidget, reason: 'the figures are what tells how much to stop');
    });
  }

  // Harm: a person who made room cannot start, since the form keeps the machine's earlier answer.
  testWidgets('after Ask again the start is offered once the machine says work can start', (tester) async {
    final (starting, machine) = await _open(tester, Mode.agent);
    starting.callIt('work');
    await tester.pumpAndSettle();
    expect(starting.ready, isFalse);

    machine.nextReadiness = _enough;
    final askedBefore = machine.canStartAsked;
    await World.tapInView(tester, 'start-ask-again');
    await tester.pumpAndSettle();
    expect(machine.canStartAsked, greaterThan(askedBefore), reason: 'the machine is asked anew');
    expect(find.byKey(const Key('not-ready')), findsNothing);
    expect(starting.ready, isTrue);
  });
}
