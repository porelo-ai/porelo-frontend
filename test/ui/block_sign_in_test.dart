import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/agent_sign_in.dart';
import 'package:porelo_frontend/src/ui/block_sign_in.dart';

import '../features/support/world.dart';

void main() {
  late FakeBackend backend;
  late List<String> left;
  late ChangeNotifier machines;

  AgentSignInForBlock signIn() => AgentSignInForBlock(
    SigningIn()
      ..machine = 'box'
      ..attachHere = (_) async {},
    machines: machines,
    on: () => backend,
    left: left.add,
  );

  setUp(() {
    backend = FakeBackend(const [])..signsIn = true;
    left = [];
    machines = ChangeNotifier();
  });

  void says(String agent, String state) => backend.signInOf[agent] = AgentSignIn(agent: agent, state: state);

  String agentOf() => backend.theAgentsItHas.first.name;

  Future<void> show(WidgetTester tester, AgentSignInForBlock it) =>
      tester.pumpWidget(MaterialApp(home: Scaffold(body: it.panel())));

  // Harm: work is handed in with an agent the machine refuses, and the person learns it only from the refusal.
  testWidgets('an agent not signed in holds the start, and its sign-in lets it go on', (tester) async {
    final agent = agentOf();
    says(agent, 'NOT_SIGNED_IN');
    final it = signIn()..follow(agent, label: 'The Agent');
    await tester.pump();
    expect(it.holds, 'Sign in to The Agent first.');
    expect(AgentSignInForBlock.boxSays(it.holds!), isFalse, reason: 'no box says it yet');
    await show(tester, it);
    expect(AgentSignInForBlock.boxSays(it.holds!), isTrue);
    expect(AgentSignInForBlock.boxSays('Choose an agent.'), isFalse);
    await tester.tap(find.byKey(const Key('sign-in-button block')));
    await tester.pump();
    expect(backend.signInStarts.single.agent, agent);
    expect(it.holds, 'Wait until the sign-in has ended.');
    expect(AgentSignInForBlock.boxSays(it.holds!), isFalse, reason: 'the box asks for no sign-in now');
    backend.signInWait!.add(const SignInWaited(stored: true));
    unawaited(backend.signInWait!.close());
    await tester.pump();
    await tester.pump();
    expect(it.holds, isNull);
    it.dispose();
    expect(left, isEmpty);
  });

  // Harm: the API key the machine holds already cannot be taken over, so the person signs in a second time.
  testWidgets('an API key the machine holds is taken over', (tester) async {
    final agent = agentOf();
    says(agent, 'NOT_SIGNED_IN');
    backend.signInRefusedAs = 'ALREADY_SIGNED_IN';
    final it = signIn()..follow(agent);
    await tester.pump();
    await show(tester, it);
    await tester.tap(find.byKey(const Key('sign-in-button block')));
    await tester.pump();
    expect(find.text('Use the API key found on the machine'), findsOneWidget);
    it.dispose();
  });

  // Harm: a start that would run, or wait for the vault by itself, is held back for good.
  for (final state in ['SIGNED_IN', 'CANNOT_SAY', 'VAULT_LOCKED', 'NO_PROVIDER']) {
    testWidgets('an agent the machine calls $state holds nothing and shows no box', (tester) async {
      says(agentOf(), state);
      final it = signIn()..follow(agentOf());
      await tester.pump();
      await show(tester, it);
      expect(it.holds, isNull);
      expect(find.byKey(const Key('sign-in-panel block')), findsNothing);
      it.dispose();
    });
  }

  // Harm: a machine that does not answer, or has no sign-ins, can start nothing any more.
  testWidgets('a machine that cannot be asked holds nothing', (tester) async {
    backend.signInsFail = const Disconnected('gone');
    final it = signIn()..follow(agentOf());
    await tester.pump();
    expect(it.holds, isNull);
    it.dispose();
    backend
      ..signInsFail = null
      ..signsIn = false;
    final older = signIn()..follow(agentOf());
    await tester.pump();
    expect(older.holds, isNull);
    older.dispose();
  });

  // Harm: the answer about the agent chosen before lets the one chosen now start, or holds it.
  testWidgets('the answer about an agent no longer chosen is dropped', (tester) async {
    says(agentOf(), 'NOT_SIGNED_IN');
    final held = backend.signInsHeld = Completer<void>();
    final it = signIn()..follow(agentOf());
    expect(it.holds, contains('still asked'));
    it.follow(null);
    held.complete();
    await tester.pump();
    expect(it.holds, isNull);
    it.dispose();
  });

  // Harm: the person closes the page and believes the sign-in ended with it.
  testWidgets('a page closed while a sign-in runs says that it goes on', (tester) async {
    backend.signInOf[agentOf()] = AgentSignIn(agent: agentOf(), state: 'NOT_SIGNED_IN', running: 'login-1');
    final it = signIn()..follow(agentOf());
    await tester.pump();
    expect(it.holds, 'Wait until the sign-in has ended.');
    it.dispose();
    expect(left.single, contains('goes on by itself on box'));
  });

  // Harm: a sign-in's terminal closed before its end blocks the form for up to 30 minutes, though the agent is signed
  // in by then.
  testWidgets('a sign-in left running holds nothing once the agent is signed in', (tester) async {
    final agent = agentOf();
    says(agent, 'NOT_SIGNED_IN');
    final it = signIn()..follow(agent);
    await tester.pump();
    await show(tester, it);
    // Its terminal is closed at once, and the login on the machine goes on.
    await tester.tap(find.byKey(const Key('sign-in-button block')));
    await tester.pump();
    expect(it.holds, 'Wait until the sign-in has ended.');
    backend.signInOf[agent] = AgentSignIn(agent: agent, state: 'SIGNED_IN', running: 'login-1');
    await tester.tap(find.text('Ask again'));
    await tester.pump();
    expect(it.holds, isNull);
    it.dispose();
    final anew = signIn()..follow(agent);
    await tester.pump();
    expect(anew.holds, isNull, reason: 'a form opened anew meets the same login');
    anew.dispose();
  });

  // Harm: once its terminal is closed, nobody can sign in again in the same form.
  testWidgets('a sign-in the machine ended with its terminal can be begun again', (tester) async {
    says(agentOf(), 'NOT_SIGNED_IN');
    final it = signIn()..follow(agentOf(), label: 'The Agent');
    await tester.pump();
    await show(tester, it);
    await tester.tap(find.byKey(const Key('sign-in-button block')));
    await tester.pump();
    // The login is gone from the machine, as it is once its terminal closed.
    says(agentOf(), 'NOT_SIGNED_IN');
    backend.signInWait!.add(const SignInWaited(stored: false, reason: 'CANCELLED'));
    unawaited(backend.signInWait!.close());
    await tester.pump();
    await tester.pump();
    expect(it.holds, 'Sign in to The Agent first.');
    expect(find.textContaining('ended without signing in'), findsOneWidget);
    await tester.tap(find.byKey(const Key('sign-in-button block')));
    await tester.pump();
    expect(backend.signInStarts, hasLength(2));
    expect(find.textContaining('was running'), findsNothing, reason: 'a new login, not the ended one');
    it.dispose();
  });

  // Harm: a sign-in made at the machine itself never lets the wizard go on, and every answer in it is lost.
  testWidgets('a sign-in made elsewhere is seen once the machine is asked again', (tester) async {
    says(agentOf(), 'NOT_SIGNED_IN');
    final it = signIn()..follow(agentOf());
    await tester.pump();
    await show(tester, it);
    says(agentOf(), 'SIGNED_IN');
    await tester.tap(find.text('Ask again'));
    await tester.pump();
    expect(it.holds, isNull);
    it.dispose();
  });

  // Harm: the answer of the connection before lets an agent start that is not signed in now.
  testWidgets('a machine reconnected is asked anew', (tester) async {
    says(agentOf(), 'SIGNED_IN');
    final it = signIn()..follow(agentOf());
    await tester.pump();
    expect(it.holds, isNull);
    backend = FakeBackend(const [])..signsIn = true;
    says(agentOf(), 'NOT_SIGNED_IN');
    machines.notifyListeners();
    await tester.pump();
    expect(it.holds, startsWith('Sign in to'));
    it.dispose();
  });
}
