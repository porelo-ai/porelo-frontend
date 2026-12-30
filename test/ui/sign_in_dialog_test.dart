import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/agent_sign_in.dart';
import 'package:porelo_frontend/src/ui/sign_in_dialog.dart';

import '../features/support/world.dart';

void main() {
  late FakeBackend backend;
  late SigningIn signingIn;
  bool? answered;

  setUp(() {
    backend = FakeBackend(const [])..signsIn = true;
    answered = null;
    signingIn = SigningIn()
      ..machine = 'box'
      ..attachHere = (_) async {};
    addTearDown(signingIn.dispose);
  });

  Future<void> open(WidgetTester tester, String state) async {
    final agent = backend.theAgentsItHas.first.name;
    backend.signInOf[agent] = AgentSignIn(agent: agent, state: state);
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SizedBox())));
    unawaited(
      showSignInDialog(
        tester.element(find.byType(SizedBox)),
        signingIn,
        backend,
        agent: agent,
        label: 'The Agent',
      ).then((signedIn) => answered = signedIn),
    );
    await tester.pumpAndSettle();
  }

  // Harm: a start the sign-in would let go stays held, or the box stands over the page once nothing is left to do.
  testWidgets('it closes by itself once the agent is signed in, whatever lies over it', (tester) async {
    await open(tester, 'NOT_SIGNED_IN');
    expect(find.text('Sign in to The Agent'), findsOneWidget);
    await tester.tap(find.byKey(const Key('sign-in-button dialog')));
    await tester.pump();
    unawaited(
      showDialog<void>(
        context: tester.element(find.byKey(const Key('sign-in-dialog'))),
        builder: (_) => const Text('its terminal'),
      ),
    );
    await tester.pump();
    backend.signInWait!.add(const SignInWaited(stored: true));
    unawaited(backend.signInWait!.close());
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.byKey(const Key('sign-in-dialog')), findsNothing);
    expect(find.text('its terminal'), findsOneWidget);
    expect(answered, isTrue);
  });

  // Harm: a box closed without a sign-in is taken for one, and the start is refused again.
  testWidgets('closed without a sign-in it answers that there is none', (tester) async {
    await open(tester, 'NOT_SIGNED_IN');
    await tester.tap(find.byKey(const Key('sign-in-dialog-close')));
    await tester.pumpAndSettle();
    expect(answered, isFalse);
  });

  // Harm: a locked vault shows an empty box, and the person does not learn why nothing can be signed in.
  testWidgets('a locked vault is said', (tester) async {
    await open(tester, 'VAULT_LOCKED');
    expect(find.byKey(const Key('sign-in-words dialog')), findsOneWidget);
  });
}
