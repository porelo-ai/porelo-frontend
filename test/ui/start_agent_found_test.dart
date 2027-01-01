import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/start_work.dart';
import 'package:porelo_frontend/src/ui/start_work_view.dart';

import '../features/support/world.dart';
import '../support/said.dart';

const _path = '/home/person/.agent/auth.json';

late FakeBackend _machine;

Future<StartWork> _open(
  WidgetTester tester,
  Readiness answer, {
  List<Map<String, dynamic>>? agents,
  List<ProviderModel>? models,
  String? signInState,
  Future<void> Function()? onImport,
  Future<void> Function()? onStore,
  Future<void> Function(Agent agent)? onLogIn,
}) async {
  tester.view.physicalSize = const Size(1400, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final machine = _machine = FakeBackend(const <Task>[])..nextReadiness = answer;
  if (agents != null) {
    machine.theAgentsItHas = agents.map((each) => Agent.from(said(contract.Agent.fromJson, each))).toList();
  }
  if (signInState != null) {
    machine.signsIn = true;
    for (final each in machine.theAgentsItHas) {
      machine.signInOf[each.name] = AgentSignIn(agent: each.name, state: signInState);
    }
  }
  if (models != null) machine.modelsOf = <String, List<ProviderModel>>{machine.theProjectsItHas.first.name: models};
  final starting = StartWork();
  addTearDown(starting.dispose);
  await starting.open(machine, machine.theProjectsItHas.first);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: StartWorkDialog(
          starting: starting,
          onStart: () => true,
          onImportTheSignIn: onImport,
          onStoreTheCredential: onStore,
          onLogIn: onLogIn,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await World.toStartStep(tester, StartPage.task);
  return starting;
}

Readiness _chosen(String source) => Readiness(
  ready: true,
  outcome: StartOutcome.ready,
  agent: 'an-agent',
  provider: 'a-provider',
  credential: 'a-provider',
  detail: '',
  agentSource: source,
  agentFoundIn: _path,
);

const _missing = Readiness(
  ready: false,
  outcome: StartOutcome.credentialMissing,
  agent: 'an-agent',
  provider: 'a-provider',
  credential: 'a-provider',
  detail: '',
  agentSource: 'SIGNED_IN',
  agentFoundIn: _path,
  importCommand: <String>['porelo', 'vault', 'import', 'an-agent'],
  storeCommand: <String>['porelo', 'vault', 'put', 'a-provider'],
);

Text _said(WidgetTester tester) => tester.widget<Text>(find.byKey(const Key('start-machine-chose')));

void main() {
  testWidgets('the form says which agent the machine chose, and where it found it', (tester) async {
    // Harm: work runs with an agent nobody saw named, on a sign-in nobody knows the place of.
    await _open(tester, _chosen('SIGNED_IN'));
    expect(_said(tester).data, allOf(contains('An Agent'), contains(_path), contains('a-provider')));
  });

  testWidgets("the field below stays where it is when the machine's choice is told", (tester) async {
    // Harm: the answer comes while the person moves to click, and the click meets another field.
    final starting = await _open(
      tester,
      const Readiness(
        ready: false,
        outcome: StartOutcome.memoryShort,
        agent: '',
        provider: '',
        credential: '',
        detail: '',
      ),
    );
    Offset place() => tester.getTopLeft(find.byKey(const Key('start-mode')));
    final before = place();
    _machine.nextReadiness = _chosen('SIGNED_IN');
    await starting.askAgain();
    await tester.pumpAndSettle();
    expect(_said(tester).data, contains('An Agent'));
    expect(place(), before);
  });

  testWidgets('a source this build does not know is said as it comes', (tester) async {
    // Harm: a newer machine's reason dropped or read as one of the known ones.
    await _open(tester, _chosen('A_NEWER_REASON'));
    expect(_said(tester).data, contains('A_NEWER_REASON'));
  });

  testWidgets('a person who picked an agent is not told the machine chose', (tester) async {
    // Harm: the form names the machine's choice beside another agent that will really run.
    final starting = await _open(tester, _chosen('FLAG'));
    starting.chooseAgent('an-agent');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('start-machine-chose')), findsNothing);
  });

  testWidgets('the picker marks each agent, signed in first, and cannot say never reads as signed out', (tester) async {
    // Harm: a person signs in again, or gives up on an agent, because it could only not be asked.
    await _open(
      tester,
      const Readiness(
        ready: false,
        outcome: StartOutcome.severalAgents,
        agent: '',
        provider: '',
        credential: '',
        detail: '',
      ),
      agents: <Map<String, dynamic>>[
        <String, dynamic>{'name': 'asks-nobody', 'label': 'Asks Nobody', 'found': 'CANNOT_SAY'},
        <String, dynamic>{'name': 'out', 'label': 'Out', 'found': 'NOT_SIGNED_IN'},
        <String, dynamic>{
          'name': 'in',
          'label': 'In',
          'found': 'SIGNED_IN',
          'foundProvider': 'a-provider',
          'foundPaths': <String>[_path],
        },
      ],
    );
    await tester.tap(find.byKey(const Key('start-agent')));
    await tester.pumpAndSettle();

    String words(String name) => tester
        .widgetList<Text>(
          find.descendant(of: find.byKey(ValueKey<String>('start-agent-choice $name')), matching: find.byType(Text)),
        )
        .map((each) => each.data)
        .join(' ');
    expect(words('in'), allOf(contains('a-provider'), contains(_path)));
    expect(words('out'), contains('not signed in'));
    expect(words('asks-nobody'), isNot(contains('not signed in')));
    expect(
      tester.getTopLeft(find.byKey(const ValueKey<String>('start-agent-choice in'))).dy,
      lessThan(tester.getTopLeft(find.byKey(const ValueKey<String>('start-agent-choice asks-nobody'))).dy),
    );
  });

  testWidgets('asked again whether work can start, the picker says what the vault holds now', (tester) async {
    // Harm: the start is free, yet the agent still reads as not signed in, so a person signs in again for nothing.
    final starting = await _open(
      tester,
      _missing,
      agents: <Map<String, dynamic>>[
        <String, dynamic>{'name': 'an-agent', 'label': 'An Agent', 'found': 'NOT_SIGNED_IN'},
      ],
      signInState: 'NOT_SIGNED_IN',
    );
    Future<String> words() async {
      await tester.ensureVisible(find.byKey(const Key('start-agent')));
      await tester.tap(find.byKey(const Key('start-agent')));
      await tester.pumpAndSettle();
      final choice = find.byKey(const ValueKey<String>('start-agent-choice an-agent')).last;
      final said = tester
          .widgetList<Text>(find.descendant(of: choice, matching: find.byType(Text)))
          .map((each) => each.data)
          .join(' ');
      await tester.tap(choice);
      await tester.pumpAndSettle();
      return said;
    }

    expect(await words(), contains('not signed in here'));
    _machine
      ..signInOf['an-agent'] = const AgentSignIn(agent: 'an-agent', state: 'SIGNED_IN')
      ..nextReadiness = _chosen('FLAG');
    await starting.askAgain();
    await tester.pumpAndSettle();
    expect(await words(), contains('signed in through the Porelo-Vault'));
  });

  testWidgets("an agent signed in through the Porelo-Vault says so, not that it is signed in on the machine", (
    tester,
  ) async {
    // Harm: a person reads a vault's credential as the agent's own sign-in on the machine, and looks for files of it
    // there that are not, or signs in again for nothing.
    await _open(
      tester,
      const Readiness(
        ready: false,
        outcome: StartOutcome.severalAgents,
        agent: '',
        provider: '',
        credential: '',
        detail: '',
      ),
      agents: <Map<String, dynamic>>[
        <String, dynamic>{
          'name': 'vaulted',
          'label': 'Vaulted',
          'found': 'SIGNED_IN',
          'foundProvider': 'a-provider',
          'foundVia': 'vault',
        },
        <String, dynamic>{'name': 'own', 'label': 'Own', 'found': 'SIGNED_IN', 'foundProvider': 'a-provider'},
      ],
    );
    await tester.tap(find.byKey(const Key('start-agent')));
    await tester.pumpAndSettle();

    String words(String name) => tester
        .widgetList<Text>(
          find.descendant(of: find.byKey(ValueKey<String>('start-agent-choice $name')), matching: find.byType(Text)),
        )
        .map((each) => each.data)
        .join(' ');
    expect(words('vaulted'), contains('signed in through the Porelo-Vault to a-provider'));
    expect(words('vaulted'), isNot(contains('signed in here')));
    expect(words('own'), contains('signed in here to a-provider'));
  });

  testWidgets('with no sign-in to run, the import is offered before storing a key', (tester) async {
    // Harm: a person retypes a key the machine could have copied, or never learns it could.
    var imported = 0;
    await _open(tester, _missing, onImport: () async => imported++, onStore: () async {});
    final import = find.byKey(const Key('start-import'));
    expect(import, findsOneWidget);
    expect(
      tester.getTopLeft(import).dy,
      lessThanOrEqualTo(tester.getTopLeft(find.byKey(const Key('store-the-credential'))).dy),
    );
    await tester.tap(import);
    await tester.pumpAndSettle();
    expect(imported, 1);
  });

  testWidgets('an agent that can sign in offers the import as well', (tester) async {
    // Harm: the sign-in box hides the one way that needs no new sign-in.
    var imported = 0;
    await _open(
      tester,
      _missing,
      agents: <Map<String, dynamic>>[
        <String, dynamic>{'name': 'an-agent', 'label': 'An Agent', 'canLogIn': true},
      ],
      onImport: () async => imported++,
      onLogIn: (_) async {},
    );
    await tester.tap(find.byKey(const Key('start-import')));
    await tester.pumpAndSettle();
    expect(imported, 1);
  });

  testWidgets('the sign-in comes first, and the import after it as the other way', (tester) async {
    // Harm: a person copies an old sign-in where signing in afresh is what the machine offers first.
    await _open(
      tester,
      _missing,
      agents: <Map<String, dynamic>>[
        <String, dynamic>{'name': 'an-agent', 'label': 'An Agent', 'canLogIn': true},
      ],
      onImport: () async {},
      onLogIn: (_) async {},
    );
    final signIn = tester.getTopLeft(find.byKey(const Key('log-in-with-the-agent')));
    final import = tester.getTopLeft(find.byKey(const Key('start-import')));
    expect(signIn.dy < import.dy || (signIn.dy == import.dy && signIn.dx < import.dx), isTrue);
  });

  testWidgets('where the machine names its login for a missing credential, it is offered before the import', (
    tester,
  ) async {
    // Harm: a person with no sign-in to copy is offered only the import, which the machine says cannot be all.
    final loggedIn = <String>[];
    await _open(
      tester,
      const Readiness(
        ready: false,
        outcome: StartOutcome.credentialMissing,
        agent: 'an-agent',
        provider: 'a-provider',
        credential: 'a-provider',
        detail: '',
        agentSource: 'SIGNED_IN',
        agentFoundIn: _path,
        loginCommand: <String>['porelo', 'vault', 'login', 'an-agent'],
        importCommand: <String>['porelo', 'vault', 'import', 'an-agent'],
      ),
      onImport: () async {},
      onLogIn: (agent) async => loggedIn.add(agent.name),
    );
    final login = find.byKey(const Key('start-vault-login'));
    expect(login, findsOneWidget);
    expect(tester.getTopLeft(login).dy, lessThanOrEqualTo(tester.getTopLeft(find.byKey(const Key('start-import'))).dy));
    await tester.tap(login);
    await tester.pumpAndSettle();
    expect(loggedIn, ['an-agent']);
  });

  testWidgets('nothing composes an import the machine did not name', (tester) async {
    // Harm: an offer of a command the machine knows cannot take this route.
    await _open(
      tester,
      const Readiness(
        ready: false,
        outcome: StartOutcome.credentialMissing,
        agent: 'an-agent',
        provider: 'a-provider',
        credential: 'a-provider',
        detail: '',
        agentSource: 'ONLY_ONE',
      ),
      onImport: () async {},
      onStore: () async {},
    );
    expect(find.byKey(const Key('start-import')), findsNothing);
  });

  testWidgets('the last step names the model that runs also once its field was emptied', (tester) async {
    // Harm: a person starts a dearer model than the one they believe runs.
    final starting = await _open(
      tester,
      _chosen('SIGNED_IN'),
      models: const <ProviderModel>[
        ProviderModel(provider: 'a-provider', model: 'the-big-one', label: 'The Big One', from: 'project'),
      ],
    );
    starting.chooseModel('');
    await World.toStartStep(tester, StartPage.review);
    final shown = tester.widget<Text>(find.byKey(const ValueKey<String>('start-answer Agent'))).data;
    expect(starting.model, isEmpty);
    expect(shown, contains('The Big One'));
    expect(shown, isNot(contains('its own default')));
  });

  testWidgets('an agent the start found signed in is never listed as one nothing can be said of', (tester) async {
    // Harm: a person signs in again for nothing, or passes over the agent that could run at once.
    final starting = await _open(
      tester,
      const Readiness(
        ready: false,
        outcome: StartOutcome.severalAgents,
        agent: '',
        provider: '',
        credential: '',
        detail: '',
        signedIn: <String>['found'],
      ),
      agents: <Map<String, dynamic>>[
        <String, dynamic>{'name': 'unsure', 'label': 'Unsure', 'found': 'CANNOT_SAY'},
        <String, dynamic>{'name': 'found', 'label': 'Found', 'found': 'CANNOT_SAY'},
      ],
    );
    Finder says(String name, String words) => find.descendant(
      of: find.byKey(ValueKey<String>('start-agent-choice $name')),
      matching: find.textContaining(words),
    );
    await tester.tap(find.byKey(const Key('start-agent')));
    await tester.pumpAndSettle();
    expect(says('found', 'cannot say'), findsNothing);
    expect(says('unsure', 'cannot say'), findsOneWidget, reason: 'nothing found it signed in');

    await tester.tap(find.byKey(const ValueKey<String>('start-agent-choice found')));
    await tester.pumpAndSettle();
    expect(starting.agent, 'found');
    await tester.tap(find.byKey(const Key('start-agent')));
    await tester.pumpAndSettle();
    expect(says('found', 'cannot say'), findsNothing, reason: 'the answer after the choice names none any more');

    _machine.nextReadiness = const Readiness(
      ready: false,
      outcome: StartOutcome.severalAgents,
      agent: '',
      provider: '',
      credential: '',
      detail: '',
      signedIn: <String>['unsure'],
    );
    await tester.tap(find.byKey(const ValueKey<String>('start-agent-choice found')));
    await tester.pumpAndSettle();
    await starting.askAgain();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('start-agent')));
    await tester.pumpAndSettle();
    expect(says('found', 'cannot say'), findsOneWidget, reason: 'signed out since, so nothing found it any more');
  });
}
