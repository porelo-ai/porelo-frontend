import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart' show CredentialHolder, CredentialInstance, CredentialRecord;
import 'package:porelo_frontend/src/app/host_token_sources.dart';
import 'package:porelo_frontend/src/ui/host_token_panel.dart';

import '../features/support/credentials.dart' show checkingAmong;
import '../features/support/world.dart' show World;

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await World.settle(tester);
}

void main() {
  testWidgets('the token page names each source with its answer, and gives only the one chosen', (tester) async {
    final given = <TokenSource>[];
    final step = HostTokenStep(
      host: 'orchard',
      sources: HostTokenSources(
        forge: 'GitHub',
        repository: 'https://github.com/acme/porelo.git',
        check: checkingAmong(
          () async => throw const DeclarationsUnread("This computer's Porelo (porelod) did not answer."),
        ),
        secrets: () => null,
      ),
      connect: () async {},
      give: (answer) async {
        given.add(answer.source);
        return null;
      },
    );
    addTearDown(step.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: HostTokenPanel(step: step)),
      ),
    );
    await step.ask();
    await World.settle(tester);
    expect(
      find.descendant(
        of: find.byKey(const Key('token-source declared')),
        matching: find.text("This computer's Porelo (porelod) did not answer."),
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('token-source typed')), findsOneWidget);
    expect(find.byKey(const Key('token-source secretsFile')), findsOneWidget);
    expect(given, isEmpty);
    await _tap(tester, find.byKey(const Key('token-give')));
    expect(given, [TokenSource.typed]);
    expect(find.byKey(const Key('token-given')), findsOneWidget);
  });

  // Harm: a person reads through every source though the token they need is found, or cannot ask again once it failed.
  testWidgets('in short a found token is said alone, and once it was refused it can be asked for again', (
    tester,
  ) async {
    final step = HostTokenStep(
      host: 'orchard',
      sources: HostTokenSources(
        forge: 'GitHub',
        repository: 'https://forge.example.org/acme/porelo.git',
        check: checkingAmong(
          () async => const [
            CredentialRecord(
              id: 'org-token',
              kind: 'token',
              holder: CredentialHolder.person,
              instance: CredentialInstance(adapter: 'github', address: 'https://forge.example.org/', path: 'acme/'),
              source: 'VAULT',
              present: true,
            ),
          ],
        ),
        secrets: () => null,
      ),
      connect: () async {},
      give: (_) async => 'orchard was given no token: refused',
    );
    addTearDown(step.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: HostTokenPanel(step: step, isShort: true)),
      ),
    );
    await step.ask();
    await World.settle(tester);
    expect(find.text("A token is in this computer's Porelo-Vault"), findsOneWidget);
    expect(find.text('orchard has no token yet'), findsOneWidget);
    expect(find.text("Give it the token from this computer's Porelo-Vault"), findsOneWidget);
    expect(find.byKey(const Key('token-source typed')), findsNothing);
    expect(find.byKey(const Key('token-ask-again')), findsNothing);
    await _tap(tester, find.byKey(const Key('token-give')));
    expect(find.text('orchard was given no token: refused'), findsOneWidget);
    expect(find.byKey(const Key('token-ask-again')), findsOneWidget);
  });

  // Harm: a second press while the first hand-over runs hands the machine the token twice.
  testWidgets('a press while the token is handed over gives nothing a second time', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var gives = 0;
    final held = Completer<String?>();
    final step = HostTokenStep(
      host: 'orchard',
      sources: HostTokenSources(
        forge: 'GitHub',
        repository: 'https://github.com/acme/porelo.git',
        check: checkingAmong(() async => const []),
        secrets: () => null,
      ),
      connect: () async {},
      give: (_) {
        gives++;
        return held.future;
      },
    );
    addTearDown(step.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: HostTokenPanel(step: step)),
      ),
    );
    await step.ask();
    await World.settle(tester);
    await _tap(tester, find.byKey(const Key('token-give')));
    await _tap(tester, find.byKey(const Key('token-give')));
    unawaited(step.giveFrom(step.offered!));
    expect(gives, 1);
    held.complete(null);
    await World.settle(tester);
    expect(find.byKey(const Key('token-given')), findsOneWidget);
  });
}
