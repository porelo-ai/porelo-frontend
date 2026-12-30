import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/start_work.dart';
import 'package:porelo_frontend/src/ui/start_work_view.dart';

import '../features/support/world.dart';

Readiness _refused(
  StartOutcome outcome, {
  String detail = '',
  ({String address, List<String> command})? missing,
  List<String> addKey = const <String>[],
  String agent = 'an-agent',
}) => Readiness(
  ready: false,
  outcome: outcome,
  agent: agent,
  provider: 'a-provider',
  credential: '',
  detail: detail,
  missingForgeCredential: missing,
  addKeyCommand: addKey,
);

Future<(StartWork, FakeBackend)> _open(
  WidgetTester tester,
  Readiness answer, {
  Mode mode = Mode.agent,
  String? agent = 'an-agent',
}) async {
  tester.view.physicalSize = const Size(1400, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final machine = FakeBackend(const <Task>[])..nextReadiness = answer;
  final starting = StartWork();
  addTearDown(starting.dispose);
  await starting.open(machine, machine.theProjectsItHas.first);
  if (agent != null) starting.chooseAgent(agent);
  starting
    ..chooseMode(mode)
    ..callIt('work');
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

/// What an online start lacks: said before the start, with the machine's own command, and held until it is there.
void main() {
  // Harm: work starts that can neither push nor sign, or the person is not told how to mend it.
  for (final (answer, words, command) in <(Readiness, String, String)>[
    (
      _refused(
        StartOutcome.forgeCredentialMissing,
        missing: (
          address: 'https://me:hunter2@forge.example.org',
          command: const <String>['porelo', 'vault', 'store', 'a forge'],
        ),
      ),
      'no credential for https://forge.example.org',
      "porelo vault store 'a forge'",
    ),
    (
      _refused(StartOutcome.signingKeyMissing, addKey: const <String>['ssh-add', '/home/me/.ssh/id_ed25519']),
      'no Ed25519 key',
      'ssh-add /home/me/.ssh/id_ed25519',
    ),
  ]) {
    testWidgets('${answer.outcome.name} is said with its command, holds the start, and is asked again', (tester) async {
      final (starting, machine) = await _open(tester, answer);
      expect(tester.widget<Text>(find.byKey(const Key('not-ready'))).data, contains(words));
      expect(find.text(command), findsOneWidget);
      expect(find.textContaining('hunter2'), findsNothing);
      expect(find.textContaining('authenticate'), findsNothing);
      expect(starting.ready, isFalse);

      machine.nextReadiness = const Readiness(
        ready: true,
        outcome: StartOutcome.ready,
        agent: 'an-agent',
        provider: 'a-provider',
        credential: 'a-provider',
        detail: '',
      );
      await World.tapInView(tester, 'start-ask-again');
      await tester.pumpAndSettle();
      expect(starting.ready, isTrue);
    });
  }

  // Harm: the machine looks at what online work needs before it settles the agent, so it names none yet, and the person
  // is told to choose an agent when all that is missing is a key.
  for (final (outcome, words) in const <(StartOutcome, String)>[
    (StartOutcome.signingKeyMissing, 'no Ed25519 key'),
    (StartOutcome.forgeCredentialMissing, 'no credential for'),
    (StartOutcome.onlineRefused, 'porelo.yml sets security_class'),
  ]) {
    testWidgets('${outcome.name} is the one thing to put right while no agent is chosen', (tester) async {
      final (starting, _) = await _open(
        tester,
        _refused(outcome, detail: 'porelo.yml sets security_class', agent: ''),
        agent: null,
      );
      expect(starting.taskProblem, contains(words));
      expect(find.textContaining('Choose the agent'), findsNothing);
      expect(find.text('Choose an agent'), findsNothing);
      expect(find.text('The machine chooses'), findsWidgets);
      expect(starting.ready, isFalse);
    });
  }

  // Harm: a credential that came in the forge's address stands on the screen.
  testWidgets('nothing of the forge\'s address but where it leads is shown', (tester) async {
    for (final (address, shown) in const <(String, String)>[
      ('https://forge.example.org/git?token=hunter2#hunter2', 'https://forge.example.org/git.'),
      ('https://me:hunt/hunter2@forge.example.org', 'the forge the work goes to'),
      ('https://me/hunter2@forge.example.org', 'the forge the work goes to'),
    ]) {
      final answer = _refused(
        StartOutcome.forgeCredentialMissing,
        missing: (address: address, command: const <String>[]),
      );
      expect(answer.whatToDo, allOf(contains(shown), isNot(contains('hunter2'))), reason: address);
    }
    await _open(tester, _refused(StartOutcome.forgeCredentialMissing));
    expect(tester.widget<Text>(find.byKey(const Key('not-ready'))).data, contains('the forge the work goes to'));
  });

  // Harm: a machine that names no command leaves an empty box, or its own words are lost.
  testWidgets('a missing credential the machine names nothing for is said in its words', (tester) async {
    final (starting, _) = await _open(tester, _refused(StartOutcome.forgeCredentialMissing, detail: 'no token for it'));
    expect(find.text('no token for it'), findsOneWidget);
    expect(find.byTooltip('Copy the command'), findsNothing);
    expect(starting.ready, isFalse);
  });

  // Harm: a task the machine cannot run online, or whose files ask for a class, starts all the same.
  for (final mode in const <Mode>[Mode.shell, Mode.agent, Mode.unattended]) {
    testWidgets('a start refused for its class is held and said in the machine\'s words, in $mode', (tester) async {
      final (starting, _) = await _open(
        tester,
        _refused(StartOutcome.onlineRefused, detail: 'porelo.yml sets security_class'),
        mode: mode,
      );
      expect(find.text('porelo.yml sets security_class'), findsWidgets);
      expect(find.textContaining('authenticate'), findsNothing);
      expect(starting.ready, isFalse);
    });
  }
}
