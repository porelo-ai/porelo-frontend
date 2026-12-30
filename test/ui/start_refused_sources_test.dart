import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/start_work.dart';
import 'package:porelo_frontend/src/ui/start_work_view.dart';

import '../features/support/world.dart';

/// The start on its step of the task, on a repository of the person's forges the machine refuses only now: its answer
/// came once the person had gone on.
Future<void> _refusedOnTheTask(WidgetTester tester, Mode mode) async {
  tester.view
    ..physicalSize = const Size(1280, 1600)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final machine = FakeBackend(const <Task>[]);
  final starting = StartWork();
  addTearDown(starting.dispose);
  await starting.open(machine, machine.theProjectsItHas.first);
  await starting.chooseWay(StartWay.myForges);
  starting
    ..putIn(const ChosenSource('https://github.com/fuinorg/utils4j.git'))
    ..chooseAgent('an-agent')
    ..chooseMode(mode)
    ..ask('do it');
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: StartWorkDialog(starting: starting, onStart: () => true),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await World.toStartStep(tester, StartPage.task);
  machine.sourceOutcomes['utils4j'] = SourceOutcome.pushRefused;
  await starting.askAgain();
  await tester.pumpAndSettle();
}

void main() {
  // Harm: a person at the keyboard reads that nobody would be watching, and looks for a fault of a run they never
  // ordered, while the reason, said twice, and a row that is not on this step leave them nothing to do.
  testWidgets('a repository refused on the step of the task is said once, and where to change it', (tester) async {
    await _refusedOnTheTask(tester, Mode.shell);
    expect(find.textContaining('takes no push'), findsOneWidget, reason: 'its reason is said once');
    expect(find.text('the machine refuses it'), findsNothing, reason: 'the kind the machine names is what is told');
    expect(find.textContaining('unattended run'), findsNothing, reason: 'a person drives this one by hand');
    expect(find.textContaining('its row says why'), findsNothing, reason: 'the rows are on another step');
    expect(find.text('A repository cannot take part as chosen; go back to Repositories to change it.'), findsOneWidget);
  });

  // Harm: a run nobody watches is refused, and its person does not learn that nothing was left behind.
  testWidgets('an unattended run still says that nothing was created', (tester) async {
    await _refusedOnTheTask(tester, Mode.unattended);
    expect(find.byKey(const Key('refused-outright')), findsOneWidget);
  });

  Future<(FakeBackend, StartWork)> overHttps(WidgetTester tester, List<CredentialRecord> records) async {
    tester.view
      ..physicalSize = const Size(1280, 1600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final machine = FakeBackend(const <Task>[])
      ..theRecords = records
      ..refusesPushOverHttps = true;
    machine.sources.reached = <ReachedRepository>[
      for (final name in const ['fuinorg/utils4j', 'fuinorg/units4j', 'acme/shop'])
        ReachedRepository(
          instance: 'https://github.com/',
          adapter: 'github',
          fullName: name,
          https: 'https://github.com/$name.git',
          ssh: 'git@github.com:$name.git',
          defaultBranch: 'main',
          push: true,
        ),
    ];
    final starting = StartWork();
    addTearDown(starting.dispose);
    await starting.open(machine, machine.theProjectsItHas.first);
    starting
      ..chooseAgent('an-agent')
      ..chooseMode(Mode.shell);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StartWorkDialog(starting: starting, onStart: () => true),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await World.toStartStep(tester, StartPage.repository);
    await starting.chooseWay(StartWay.myForges);
    await tester.pumpAndSettle();
    return (machine, starting);
  }

  const key = CredentialRecord(
    id: 'github-key',
    kind: 'ssh-key',
    holder: CredentialHolder.person,
    instance: CredentialInstance(adapter: 'github', address: 'ssh://github.com/', path: 'fuinorg'),
  );

  // Harm: work cannot start though the machine holds the key that would take it there.
  testWidgets('what takes no push over HTTPS is reached over SSH with one press', (tester) async {
    final (_, starting) = await overHttps(tester, const [key]);
    for (final name in const ['fuinorg/utils4j', 'fuinorg/units4j']) {
      await World.tapInView(tester, 'start-forge-repository $name');
    }
    await tester.pumpAndSettle();
    expect(find.textContaining('take no push over HTTPS'), findsOneWidget, reason: 'one problem, said once');
    expect(starting.repositoryProblem, isNotNull);

    await World.tapInView(tester, 'start-over-ssh');
    await tester.pumpAndSettle();
    expect(starting.sources.map((each) => each.address), [
      'git@github.com:fuinorg/utils4j.git',
      'git@github.com:fuinorg/units4j.git',
    ]);
    expect(starting.repositoryProblem, isNull);
    expect(find.textContaining('no push'), findsNothing);

    await World.tapInView(tester, 'start-forge-repository fuinorg/units4j');
    await tester.pumpAndSettle();
    expect(starting.sources.single.takes, 'utils4j', reason: 'its row still takes it out');
  });

  // Harm: a person cannot recognize what they chose, and starts work in the wrong repository.
  testWidgets('a chosen repository is called the same once the search no longer finds it', (tester) async {
    final (_, starting) = await overHttps(tester, const [key]);
    await World.tapInView(tester, 'start-forge-repository fuinorg/units4j');
    await tester.pumpAndSettle();
    List<String?> said(String row) => tester
        .widgetList<Text>(find.descendant(of: find.byKey(Key(row)), matching: find.byType(Text)))
        .map((each) => each.data)
        .toList();
    final listed = said('start-forge-repository fuinorg/units4j');
    expect(listed, ['units4j', contains('fuinorg/units4j')]);

    await tester.enterText(find.byKey(const Key('start-forges-search')), 'shop');
    await tester.pumpAndSettle();
    expect(said('start-source-chosen https://github.com/fuinorg/units4j.git'), listed);

    await World.tapInView(tester, 'start-over-ssh');
    await tester.pumpAndSettle();
    const overSsh = 'start-source-chosen git@github.com:fuinorg/units4j.git';
    expect(said(overSsh), listed, reason: 'its address over SSH is the same repository');

    await World.toStartStep(tester, StartPage.task);
    await World.toStartStep(tester, StartPage.repository);
    expect(said(overSsh), listed, reason: 'the step was left and entered again');

    starting
      ..takeOut('git@github.com:fuinorg/units4j.git')
      ..putIn(const ChosenSource('https://github.com/fuinorg/other.git'));
    await tester.pumpAndSettle();
    expect(
      said('start-source-chosen https://github.com/fuinorg/other.git').first,
      contains('github.com/fuinorg/other'),
    );
  });

  // Harm: the line under the buttons sends a person away from the way the step offers right above it.
  testWidgets('the step of the task names SSH where it offers it', (tester) async {
    final (machine, starting) = await overHttps(tester, const [key]);
    machine.refusesPushOverHttps = false;
    await World.tapInView(tester, 'start-forge-repository fuinorg/utils4j');
    await tester.pumpAndSettle();
    await World.toStartStep(tester, StartPage.task);
    machine.refusesPushOverHttps = true;
    await starting.askAgain();
    await tester.pumpAndSettle();
    expect(find.text('A repository cannot take part as chosen; use SSH above, or go back to Repositories.'), findsOne);
    await World.tapInView(tester, 'start-over-ssh');
    await tester.pumpAndSettle();
    expect(starting.taskProblem, isNull);
  });

  // Harm: a token that serves the forge's lists alone leaves the person without the way their key opens.
  testWidgets('what no credential serves over HTTPS is reached over SSH with one press too', (tester) async {
    final (machine, starting) = await overHttps(tester, const [key]);
    machine.saysOfPushOverHttps = SourceOutcome.credentialMissing;
    await World.tapInView(tester, 'start-forge-repository fuinorg/utils4j');
    await tester.pumpAndSettle();
    expect(find.textContaining('holds no credential'), findsOneWidget);
    await World.tapInView(tester, 'start-over-ssh');
    await tester.pumpAndSettle();
    expect(starting.sources.single.address, 'git@github.com:fuinorg/utils4j.git');
    expect(starting.repositoryProblem, isNull);
  });

  // Harm: a person presses a way that cannot work, or is not told what is missing for it.
  testWidgets('a repository no key serves is named with what is missing, beside the way for the others', (
    tester,
  ) async {
    final (_, starting) = await overHttps(tester, const [key]);
    for (final name in const ['fuinorg/utils4j', 'acme/shop']) {
      await World.tapInView(tester, 'start-forge-repository $name');
    }
    await tester.pumpAndSettle();
    expect(find.text('Use SSH for utils4j'), findsOneWidget);
    expect(find.textContaining('holds no SSH key that may fetch and push at github.com/acme.'), findsOneWidget);
    await World.tapInView(tester, 'start-over-ssh');
    await tester.pumpAndSettle();
    expect(starting.sources.last.address, 'https://github.com/acme/shop.git');
    expect(find.byKey(const Key('start-over-ssh')), findsNothing);
  });

  // Harm: a start refused once more, after its dialog closed, leaves the person without the way that works.
  testWidgets('a start opened again after its refusal still offers SSH', (tester) async {
    final (machine, starting) = await overHttps(tester, const [key]);
    machine.refusesPushOverHttps = false;
    await World.tapInView(tester, 'start-forge-repository fuinorg/utils4j');
    await tester.pumpAndSettle();
    await World.toStartStep(tester, StartPage.task);
    final pressed = starting.press()!;
    final project = starting.project!;
    machine.refusesPushOverHttps = true;
    starting.close();
    await tester.pumpWidget(const SizedBox());
    await starting.openAgain(machine, project, pressed.choices, const DaemonRefusal('a.Refusal', {}));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StartWorkDialog(starting: starting, onStart: () => true),
        ),
      ),
    );
    await starting.askAgain();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('start-over-ssh')), findsOneWidget);
  });

  // Harm: the list arrives while the person moves to click, the dialog shifts, and the click chooses a repository
  // nobody meant.
  testWidgets('nothing the person is about to click moves when the list arrives', (tester) async {
    await overHttps(tester, const [key]);
    Offset of(String key) => tester.getTopLeft(find.byKey(Key(key)));
    Future<void> lookFor(String typed) async {
      await tester.enterText(find.byKey(const Key('start-forges-search')), typed);
      await tester.pumpAndSettle();
    }

    await lookFor('found nowhere');
    final (search, leave, next) = (of('start-forges-search'), of('wizard-leave'), of('wizard-next'));

    await lookFor('');

    expect(find.byKey(const Key('start-forge-repository fuinorg/utils4j')), findsOneWidget);
    expect(of('start-forges-search'), search, reason: 'the search stays under the pointer');
    expect((of('wizard-leave'), of('wizard-next')), (leave, next), reason: 'the ways on and out stay too');
  });

  // Harm: the machine's answer comes seconds later and pushes the fields away, so the person types or clicks into
  // another one.
  testWidgets('no field moves when what the machine lacks is told late', (tester) async {
    final (machine, starting) = await overHttps(tester, const [key]);
    await World.tapInView(tester, 'start-forge-repository fuinorg/utils4j');
    await tester.pumpAndSettle();
    await World.tapInView(tester, 'start-over-ssh');
    await tester.pumpAndSettle();
    await World.tapInView(tester, 'wizard-next');
    await tester.pumpAndSettle();
    List<Offset> places() => [
      for (final key in const ['start-name', 'start-agent', 'start-model', 'wizard-leave'])
        tester.getTopLeft(find.byKey(Key(key))),
    ];
    final before = places();
    expect(find.byKey(const Key('not-ready')), findsNothing);

    machine.nextReadiness = const Readiness(
      ready: false,
      outcome: StartOutcome.memoryShort,
      agent: 'an-agent',
      provider: '',
      credential: '',
      detail: 'Porelo waits, since the machine is short of memory.',
    );
    await starting.askAgain();
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('not-ready')), findsOneWidget);
    expect(places(), before);
  });
}
