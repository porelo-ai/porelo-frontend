import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/common.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/links.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/host_session.dart';
import 'package:porelo_frontend/src/app/forge.dart';
import 'package:porelo_frontend/src/app/forge_connection.dart';
import 'package:porelo_frontend/src/ui/command_menu.dart';
import 'package:porelo_frontend/src/ui/forges_page.dart';
import 'package:porelo_frontend/src/ui/forges_view.dart';

import '../features/support/world.dart';
import '../support/said.dart' as answers;

class _WaitingTokens extends MemoryForgeTokens {
  final answer = Completer<String?>();

  @override
  Future<String?> read(String forge) => answer.future;
}

class _IdentityForge extends FakeForge {
  bool failRead = false;
  @override
  Future<ForgeAccount> whoAmI() async => const ForgeAccount('alice');
  @override
  Future<List<ForgeRepository>> repositories() async {
    if (failRead) throw const ForgeRefused('The forge cannot be read.');
    return super.repositories();
  }
}

/// Tokens holding one for forge.example.org, as the terminal command keeps it when a token is added for its page.
Future<MemoryForgeTokens> _pageTokens() async => MemoryForgeTokens()..write('forge.example.org', 'ghp_page');

const _repository = ForgeRepository(
  fullName: 'acme/api',
  sshUrl: 'git@forge.example.org:acme/api.git',
  httpsUrl: 'https://forge.example.org/acme/api.git',
  defaultBranch: 'main',
  admin: true,
  push: true,
  private: true,
);

/// A token declared on the machine for the organization's address and kept in its vault, as `Credentials` answers it.
const _declared = CredentialRecord(
  id: 'token-github-com',
  instance: CredentialInstance(adapter: 'github', address: 'https://github.com/', path: 'porelo-ai/'),
  holder: CredentialHolder.person,
  kind: 'token',
  source: 'VAULT',
  present: true,
);

void main() {
  // Harm: a host forge is mistaken for central or counted twice.
  testWidgets('Central forges lists and counts only the central forge beside a tunneled host forge', (tester) async {
    tester.view
      ..physicalSize = const Size(1280, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await World.startBackend(World.work);
    await World.startApp(tester);
    await World.forgeTokens.write('github.com', World.forge.accepts);
    await World.forges.add(name: 'Central', address: 'github.com');
    World.forges.setHostEntries([
      ForgeEntry(
        id: 'host/first',
        kind: 'forgejo',
        name: 'First forge',
        address: 'public.example.org',
        hostMachine: 'first',
        tunnelAddress: Uri.parse('http://first.localhost:3001/'),
      ),
    ]);
    World.shell.goTo(Section.forges);
    await World.settle(tester);
    expect(find.text('Central forges'), findsWidgets);
    expect(find.byKey(const ValueKey('forges-row github.com')), findsOneWidget);
    expect(find.byKey(const ValueKey('forges-row host/first')), findsNothing);
    expect(find.text('First forge'), findsNothing);
    expect(find.text('1 forge'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('rail-forges-count'))).data, '1');
    expect(tester.takeException(), isNull);
  });

  // Harm: a forge list still waiting for its source falsely reports a successful empty read.
  testWidgets('an unread forge list does not report a successful empty read', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final tokens = _WaitingTokens();
    final forges = ForgeConnection(tokens);
    addTearDown(forges.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ForgesPage(forges: forges, usedBy: (_) => [], onOpen: (_) {}),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('No forges yet.'), findsNothing);
    expect(find.text('0 forges'), findsNothing);
    expect(find.text('not read'), findsOneWidget, reason: 'the head explains the missing rows');
    expect(find.text('Reading…'), findsOneWidget, reason: 'the card says they are being read');
    await tester.pumpWidget(const SizedBox.shrink());
    tokens.answer.complete(null);
    await World.settle(tester);
  });

  // Harm: a forge that has not answered looks empty, and a phone loses which forge it is acting on.
  testWidgets('an unread forge is not empty and keeps its phone identity', (tester) async {
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final forges = ForgeConnection(MemoryForgeTokens())
      ..current = const ForgeEntry(id: 'central', kind: 'github', name: 'Central', address: 'forge.example.org');
    addTearDown(forges.dispose);
    Future<void> show() => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ForgePage(forges: forges, usedBy: (_) => [], usedOn: (_) => []),
        ),
      ),
    );
    await show();
    expect(find.byKey(const Key('forge-title')), findsOneWidget);
    expect(find.text('No central yet.'), findsNothing);
    expect(find.text('No repositories yet.'), findsNothing);
    expect(find.text('not read'), findsNWidgets(2));
    forges.repositories = [];
    await tester.pumpWidget(const SizedBox.shrink());
    await show();
    expect(find.text('No repositories yet.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // Harm: a person who set up by the command line is told the machine holds nothing, and to paste a token again.
  group('what the machine already holds', () {
    test('a forge declared on the machine is listed once, beside one set up here for the same host', () {
      const setUp = ForgeEntry(id: 'github.com', kind: 'github', name: 'GitHub', address: 'github.com');
      const registry = CredentialRecord(
        id: 'registry-token',
        instance: CredentialInstance(adapter: 'ghcr', address: 'https://ghcr.io/'),
        holder: CredentialHolder.person,
        exception: CredentialException(service: 'registry'),
        kind: 'token',
        source: 'VAULT',
      );
      final alone = listedForges(const [], const [_declared, registry]);
      String ids(ListedForge forge) => [for (final held in forge.held) held.id].join(' ');
      expect([for (final each in alone) (each.address, each.entry, ids(each))], [('github.com', null, _declared.id)]);
      final both = listedForges(const [setUp], const [_declared, registry]);
      expect(
        [for (final each in both) (each.address, each.entry?.id, ids(each))],
        [('github.com', 'github.com', _declared.id)],
      );
    });

    testWidgets('Central forges says where it comes from, marks the organization, and asks for no token', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(1280, 800)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final forges = ForgeConnection(MemoryForgeTokens());
      addTearDown(forges.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ForgesPage(
              forges: forges,
              usedBy: (_) => [],
              onOpen: (_) {},
              held: const [_declared],
              heldOn: 'build',
              organizationForge: 'github.com',
            ),
          ),
        ),
      );
      await World.settle(tester);
      final row = find.byKey(const ValueKey('forges-row held github.com'));
      expect(row, findsOneWidget);
      expect(
        find.descendant(of: row, matching: find.textContaining('held on build: token-github-com, a token for')),
        findsOneWidget,
      );
      expect(find.descendant(of: row, matching: find.textContaining("organization's forge")), findsOneWidget);
      expect(
        find.descendant(of: row, matching: find.byType(CommandMenu)),
        findsNothing,
        reason: 'nothing to sign in',
      );
    });
  });

  // Harm: right after creating a Porelo organization on GitHub, *Central forges* said 0 and asked for the token again.
  group('creating a Porelo organization lists its forge', () {
    ForgeConnection forges(ForgeTokens tokens) {
      final made = ForgeConnection(tokens);
      addTearDown(made.dispose);
      return made;
    }

    test('from the address of its repository, in either form, once', () async {
      for (final address in ['git@forge.example.org:acme/org.git', 'https://forge.example.org/acme/org.git']) {
        final each = forges(MemoryForgeTokens());
        await each.enterForgeOf(address);
        await each.enterForgeOf(address);
        expect([for (final entry in each.entries) entry.address], ['forge.example.org']);
      }
    });

    test('and leaves open the forge the person has open', () async {
      final tokens = MemoryForgeTokens();
      final each = ForgeConnection(tokens, identityAccess: (_) async => throw const ForgeRefused('no'));
      addTearDown(each.dispose);
      final open = await each.addIdentity(name: 'Mine', address: 'mine.example.org');
      await each.enterForgeOf('git@forge.example.org:acme/org.git');
      expect(each.current?.id, open?.id);
      expect(each.entries, hasLength(2));
    });

    test('and says why where no token is kept here, asking for nothing', () async {
      final each = forges(MemoryForgeTokens());
      await each.enterForgeOf('git@forge.example.org:acme/org.git');
      expect(each.entries, hasLength(1));
      expect(each.problem, isNotNull);
    });
  });

  group('a forge\'s token in the machine\'s vault', () {
    /// What the machine named for the forge's address: the instance its adapter serves there.
    late FakeBackend named;
    late int refreshes;
    FakeTerminal? terminal;
    setUp(() {
      refreshes = 0;
      terminal = null;
      named = FakeBackend([])
        ..nextCheck = const CredentialChecked(
          outcome: 'NO_CREDENTIAL',
          instance: CredentialInstance(adapter: 'github', address: 'https://forge.example.org/'),
        );
    });

    Future<List<List<String>>> pump(WidgetTester tester, String address, {ForgeTokenVault? vault}) async {
      tester.view
        ..physicalSize = const Size(1280, 1200)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final terminals = <List<String>>[];
      final forges = ForgeConnection(MemoryForgeTokens());
      addTearDown(forges.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => forgeMenu(
                context,
                forges,
                ForgeEntry(id: 'f', kind: 'github', name: 'Central', address: address),
                (_) => [],
                said: (_) {},
                tokenVault:
                    vault ??
                    ForgeTokenVault(
                      machine: Machine.local(),
                      answers: true,
                      backend: named,
                      afterStore: () async => refreshes++,
                      open: (executable, arguments, {int columns = 80, int rows = 24}) {
                        terminals.add([executable, ...arguments]);
                        return terminal = FakeTerminal([]);
                      },
                    ),
              ),
            ),
          ),
        ),
      );
      await World.settle(tester);
      await World.tapInView(tester, 'forges-menu Central');
      return terminals;
    }

    MenuItemButton item(WidgetTester tester) =>
        tester.widget<MenuItemButton>(find.byKey(const ValueKey<String>('forge.storeToken')));

    // Harm: the token entered in a form of this interface, or stored by a vault name no credential record names.
    testWidgets('is typed in a terminal on the machine, as a credential of the forge\'s instance', (tester) async {
      final terminals = await pump(tester, 'Forge.Example.org');
      await World.tapInView(tester, 'forge.storeToken');
      expect(terminals, [
        [
          'porelo',
          'credentials',
          'declare',
          '--id=token-forge-example-org',
          '--instance=github@https://forge.example.org/',
          '--holder=PERSON',
          '--kind=token',
        ],
      ]);
      expect(terminals.expand((each) => each), isNot(contains('vault')), reason: 'no vault put: the record is the way');
      expect(named.checkedNeeds.single.address, 'https://forge.example.org/', reason: 'the machine maps the address');
      expect(find.byType(TextField), findsNothing);
    });

    // Harm: a person is offered a vault the machine does not have, and reads a failure.
    testWidgets('is not offered where the machine has no vault', (tester) async {
      named.offersOnly({PoreloFunction.gate});
      await pump(tester, 'forge.example.org');
      expect(find.byKey(const ValueKey<String>('forge.storeToken')), findsNothing);
      expect(find.byKey(const ValueKey<String>('forge.remove')), findsOneWidget);
    });

    // Harm: the page keeps saying the machine holds no token after one was typed, until a refresh by hand.
    testWidgets('is read again once the terminal is put away, and not before', (tester) async {
      await pump(tester, 'forge.example.org');
      await World.tapInView(tester, 'forge.storeToken');
      expect(refreshes, 0, reason: 'the terminal is still open');

      terminal!.endsWith(0);
      await World.settle(tester);
      expect(refreshes, 0, reason: 'ended is not put away');
      await World.tapInView(tester, 'unlock-done');

      expect(refreshes, 1);
    });

    group('with a forge that signs in', () {
      void signsIn(String readiness) => named.theAdapters = <AdapterInfo>[
        AdapterInfo(
          adapter: 'github',
          services: const <AdapterService>[
            AdapterService(
              name: 'review',
              contract: 'Review',
              version: 2,
              functions: <String>['read', 'sign-in'],
              credentialKinds: <String>['token'],
            ),
          ],
          instances: <AdapterInstance>[
            AdapterInstance(service: 'review', address: 'https://forge.example.org/', signIn: readiness),
          ],
        ),
      ];
      const signIn = ['porelo', 'credentials', 'sign-in', '--instance=github@https://forge.example.org/'];

      // Harm: a person is made to make and paste a token where the forge would sign them in.
      testWidgets('a ready sign-in runs in the terminal, and no token is typed', (tester) async {
        signsIn('READY');
        final terminals = await pump(tester, 'forge.example.org');
        await World.tapInView(tester, 'forge.storeToken');
        expect(terminals, [signIn]);
        expect(find.byKey(const Key('forge-sign-in-or-paste')), findsNothing);
      });

      // Harm: a sign-in is started where the forge has no client for Porelo, and fails in the browser.
      testWidgets('without a client id the token is pasted, and the page says why', (tester) async {
        signsIn('NO_CLIENT_ID');
        final terminals = await pump(tester, 'forge.example.org');
        await World.tapInView(tester, 'forge.storeToken');
        expect(terminals.single, contains('declare'));
        expect(find.textContaining('No client id is entered'), findsOneWidget);
      });

      // Harm: where the machine cannot say yet, the person is given one way only and stuck when it fails.
      for (final (choice, word) in [('forge-sign-in', 'sign-in'), ('forge-paste-instead', 'declare')]) {
        testWidgets('a sign-in not named yet lets the person choose, and $choice runs $word', (tester) async {
          signsIn('');
          final terminals = await pump(tester, 'forge.example.org');
          await World.tapInView(tester, 'forge.storeToken');
          expect(find.byKey(const Key('forge-sign-in-or-paste')), findsOneWidget);
          expect(terminals, isEmpty);
          await World.tapInView(tester, choice);
          expect(terminals.single, contains(word));
        });
      }
    });

    // Harm: a hostile address becomes an option of the command, or names another forge's entry.
    for (final hostile in [
      '--help',
      '--help.example.org',
      '-x.example.org',
      'forge.example.org other.example.org',
      'forge.example.org/../other',
      'forge.example.org\nother',
      'forge.example.org:3000',
      'user@forge.example.org',
      'forge.example.org;echo marker',
      r'$(echo marker).example.org',
      '',
      'nodots',
    ]) {
      testWidgets('the address "$hostile" names no entry and no command', (tester) async {
        final terminals = await pump(tester, hostile);
        expect(item(tester).enabled, isFalse);
        expect(find.textContaining('no plain server name'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey<String>('forge.storeToken')), warnIfMissed: false);
        await World.settle(tester);
        expect(terminals, isEmpty);
      });
    }

    testWidgets('says why when the selected machine does not answer', (tester) async {
      await pump(
        tester,
        'forge.example.org',
        vault: ForgeTokenVault(machine: Machine.local(), answers: false, backend: named),
      );
      expect(item(tester).enabled, isFalse);
      expect(find.textContaining('does not answer'), findsOneWidget);
    });
  });

  // Harm: a removed menu entry strands a repository in default with no way to stop working on it.
  testWidgets('the repository menu removes work in the Default project and preserves other repositories', (
    tester,
  ) async {
    await World.startBackend(World.work);
    World.backend.inDefault = [
      const DefaultRepository(name: 'api', upstream: 'https://forge.example.org/acme/api.git', checkout: ''),
      const DefaultRepository(name: 'other', upstream: 'https://forge.example.org/acme/other.git', checkout: ''),
    ];
    World.backend.theProjectsItHas.add(
      Project.from(
        answers.said(contract.Project.fromJson, {
          'name': defaultProject,
          'repositories': [
            {'name': 'api', 'upstream': 'https://forge.example.org/acme/api.git'},
            {'name': 'other', 'upstream': 'https://forge.example.org/acme/other.git'},
          ],
        }),
      ),
    );
    await World.startApp(tester);
    await World.forgeTokens.write('forge.example.org', World.forge.accepts);
    World.forge.repositoriesHere.add(_repository);
    await World.forges.add(name: 'Central', address: 'forge.example.org');
    World.shell.goTo(Section.forge);
    await World.settle(tester);
    await World.tapInView(tester, 'forge-repository-menu acme/api');
    await World.tapInView(tester, 'repository.defaultRemove');
    expect(World.backend.inDefault.map((repository) => repository.name), ['other']);
  });

  // Harm: hiding trusted-machine tools prevents removal of obsolete message-signing access.
  testWidgets('the repository menu opens its trusted-machine tools', (tester) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    await World.forgeTokens.write('forge.example.org', World.forge.accepts);
    World.forge.repositoriesHere.add(_repository);
    await World.forges.add(name: 'Central', address: 'forge.example.org');
    World.shell.goTo(Section.forge);
    await World.settle(tester);
    await World.tapInView(tester, 'forge-repository-menu acme/api');
    await World.tapInView(tester, 'repository.tools');
    expect(find.byKey(const Key('project-forge-dialog')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  // Harm: renaming a forge must not replace its SSH authentication or create a second connection.
  testWidgets('renaming an identity forge preserves its connection without opening a token terminal', (tester) async {
    tester.view
      ..physicalSize = const Size(1280, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final terminals = <List<String>>[];
    final forge = _IdentityForge();
    final forges = ForgeConnection(
      await _pageTokens(),
      forgeFor: (_, _) => forge,
      openTerminal: (executable, arguments, {int columns = 80, int rows = 24}) {
        terminals.add([executable, ...arguments]);
        return FakeTerminal([]);
      },
    );
    addTearDown(forges.dispose);
    await forges.addIdentity(name: 'Central', address: 'forge.example.org');
    await forges.addPageToken(forges.entries.single);
    final entry = forges.entries.single;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ForgePage(forges: forges, usedBy: (_) => [], usedOn: (_) => []),
        ),
      ),
    );
    await World.settle(tester);
    await World.tapInView(tester, 'forges-menu Central');
    await World.tapInView(tester, 'forge.rename');
    await tester.enterText(find.byKey(const Key('forge-name')), 'Work');
    await World.tapInView(tester, 'forge-connect');
    expect(forges.entries.map((each) => (each.id, each.name, each.authentication)), [(entry.id, 'Work', 'ssh')]);
    expect(forges.connected, isTrue);
    expect(terminals, isEmpty);
  });

  // Harm: the page offers to trust a forge's comments, a choice that no longer reaches any machine, or hides that each
  // project's file decides it and which machine cannot reach the forge.
  testWidgets("a forge's comments are each project's choice, and the page offers none", (tester) async {
    tester.view
      ..physicalSize = const Size(1280, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final forge = _IdentityForge();
    final forges = ForgeConnection(MemoryForgeTokens(), identityAccess: (_) async => forge);
    addTearDown(forges.dispose);
    await forges.addIdentity(name: 'Central', address: 'forge.example.org');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ForgePage(
            forges: forges,
            usedBy: (_) => [],
            usedOn: (_) => [],
            notKnown: (host) => ["fedora's adapters serve no forge at $host, so its tasks cannot reach it."],
          ),
        ),
      ),
    );
    await World.settle(tester);
    expect(tester.widget<Text>(find.byKey(const Key('forge-comments'))).data, contains("each project's choice"));
    expect(
      tester.widget<Text>(find.byKey(const Key('forge-not-known'))).data,
      contains('no forge at forge.example.org'),
    );

    await World.tapInView(tester, 'forges-menu Central');
    await World.settle(tester);
    expect(find.byKey(const Key('forge.checkAccess')), findsOneWidget, reason: 'the menu is open');
    expect(find.byKey(const Key('forge.comments')), findsNothing);
  });

  late OpenLink previousOpenLink;
  setUp(() => previousOpenLink = openLink);
  tearDown(() => openLink = previousOpenLink);
  // Harm: equal repository names on loopback ports must not navigate to another host's project.
  test('host forge matching keeps the tunnel port in repository identity', () {
    final entry = ForgeEntry(
      id: 'host/first',
      kind: 'forgejo',
      name: 'First',
      address: 'public.example.org',
      hostMachine: 'first',
      tunnelAddress: Uri.parse('http://127.0.0.1:3001/'),
      gitAddress: Uri.parse('http://127.0.0.1:4001/'),
    );
    expect(forgeHoldsUrl(entry, 'http://127.0.0.1:3001/acme/api.git'), isTrue);
    expect(forgeHoldsUrl(entry, 'http://127.0.0.1:3002/acme/api.git'), isFalse);
    expect(forgeHoldsUrl(entry, 'http://127.0.0.1:4001/acme/api.git'), isTrue);
    expect(forgeHoldsUrl(entry, 'http://127.0.0.1:4002/acme/api.git'), isFalse);
    expect(forgeHoldsUrl(entry, 'https://127.0.0.1:3001/acme/api.git'), isFalse);
  });

  // Harm: matching owner/repository names on another forge must not open the wrong project.
  testWidgets('a repository menu does not offer a project on another forge', (tester) async {
    await World.startBackend(World.work);
    World.backend.theProjectsItHas = [
      Project.from(
        answers.said(contract.Project.fromJson, {
          'name': 'checkout',
          'file': '/srv/checkout/project.yml',
          'repositories': [
            {'name': 'checkout', 'own': true, 'upstream': 'git@other.example.org:acme/api.git'},
          ],
        }),
      ),
    ];
    await World.startApp(tester);
    World.forges.current = const ForgeEntry(
      id: 'central',
      kind: 'github',
      name: 'Central',
      address: 'forge.example.org',
    );
    World.forges.account = const ForgeAccount('alice');
    World.forges.repositories = [_repository];
    World.shell.goTo(Section.forge);
    await World.settle(tester);
    await World.tapInView(tester, 'forge-repository-menu acme/api');
    expect(find.byKey(const Key('repository.project')), findsNothing);
  });

  // Harm: starting work must not remove a repository that is already in default.
  testWidgets('working in the Default project preserves an already listed repository', (tester) async {
    tester.view
      ..physicalSize = const Size(1280, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final forge = _IdentityForge()..repositoriesHere.add(_repository);
    final backend = FakeBackend([])
      ..inDefault = [DefaultRepository(name: 'api', upstream: _repository.httpsUrl, checkout: '')];
    addTearDown(backend.stop);
    final forges = ForgeConnection(await _pageTokens(), forgeFor: (_, _) => forge);
    addTearDown(forges.dispose);
    await forges.addIdentity(name: 'Central', address: 'forge.example.org');
    await forges.addPageToken(forges.entries.single);
    final starts = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ForgePage(
            forges: forges,
            usedBy: (_) => [],
            usedOn: (_) => [],
            machine: backend,
            inDefault: (_) => true,
            onStartWork: (project) async {
              starts.add(project);
            },
          ),
        ),
      ),
    );
    await World.settle(tester);
    await World.tapInView(tester, 'forge-repository-menu acme/api');
    await World.tapInView(tester, 'repository.default');
    expect(backend.inDefault.map((repository) => repository.name), ['api']);
    expect(starts, ['default']);
  });

  // Harm: a delayed access response must not re-enable an endpoint after tunnel loss.
  test('a delayed host access result cannot restore a withdrawn tunnel', () async {
    final answer = Completer<Forge>();
    final forges = ForgeConnection(MemoryForgeTokens(), identityAccess: (_) => answer.future);
    addTearDown(forges.dispose);
    final entry = ForgeEntry(
      id: 'host/first',
      kind: 'forgejo',
      name: 'First',
      address: 'public.example.org',
      hostMachine: 'first',
      tunnelAddress: Uri.parse('http://first.localhost:3001/'),
    );
    forges.setHostEntries([entry]);
    final checking = forges.choose(entry);
    forges.setHostEntries([]);
    answer.complete(_IdentityForge());
    await checking;
    expect(forges.current?.browserAddress, isNull);
    expect(forges.connected, isFalse);
  });

  // Harm: a lost tunnel leaves an old endpoint that a different local process can take over.
  test('a host forge loses its old browser endpoint when its tunnel is withdrawn', () async {
    final forge = _IdentityForge();
    final forges = ForgeConnection(MemoryForgeTokens(), identityAccess: (_) async => forge);
    addTearDown(forges.dispose);
    final entry = ForgeEntry(
      id: 'host/first',
      kind: 'forgejo',
      name: 'First',
      address: 'public.example.org',
      hostMachine: 'first',
      tunnelAddress: Uri.parse('http://first.localhost:3001/'),
    );
    forges.setHostEntries([entry]);
    await forges.choose(entry);
    expect(forges.current!.browserAddress, entry.tunnelAddress);
    forges.setHostEntries([]);
    expect(forges.current?.browserAddress, isNull);
    expect(forges.connected, isFalse);
  });

  // Harm: merely opening a forge must not solicit or transport a token.
  testWidgets('opening a forge defaults to identity and leaves token entry to its explicit menu', (tester) async {
    tester.view
      ..physicalSize = const Size(1280, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final terminals = <List<String>>[];
    final forges = ForgeConnection(
      MemoryForgeTokens(),
      openTerminal: (executable, arguments, {int columns = 80, int rows = 24}) {
        terminals.add([executable, ...arguments]);
        return FakeTerminal([]);
      },
    );
    addTearDown(forges.dispose);
    final entry = await forges.addIdentity(name: 'Central', address: 'forge.example.org');
    expect(entry!.authentication, 'ssh');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ForgePage(forges: forges, usedBy: (_) => [], usedOn: (_) => []),
        ),
      ),
    );
    await World.settle(tester);
    expect(find.byType(ForgeForm), findsNothing);
    expect(terminals, isEmpty);
    await World.tapInView(tester, 'forges-menu Central');
    await World.tapInView(tester, 'forge.useToken');
    await World.tapInView(tester, 'forge-connect');
    expect(terminals, [
      [poreloHost(), 'key', 'set', 'forge.example.org'],
    ]);
    expect(
      find.byWidgetPredicate((widget) => widget is TextField && widget.obscureText),
      findsNothing,
      reason: 'the terminal takes the token instead of a secret field',
    );
    await tester.pumpWidget(const SizedBox());
  });

  // Harm: a forge set up by key says a feature is not there yet, or adding a token for its page turns its git to HTTPS.
  testWidgets('a forge set up by key offers a token for its page, typed in the terminal, and keeps git on the key', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(1280, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final terminals = <List<String>>[];
    final opened = <FakeTerminal>[];
    final forges = ForgeConnection(
      await _pageTokens(),
      forgeFor: (_, _) => _IdentityForge(),
      openTerminal: (executable, arguments, {int columns = 80, int rows = 24}) {
        terminals.add([executable, ...arguments]);
        final terminal = FakeTerminal([]);
        opened.add(terminal);
        return terminal;
      },
    );
    addTearDown(forges.dispose);
    await forges.addIdentity(name: 'Central', address: 'forge.example.org');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ForgePage(forges: forges, usedBy: (_) => [], usedOn: (_) => []),
        ),
      ),
    );
    await World.settle(tester);
    expect(find.textContaining('git by SSH key · page needs a token'), findsWidgets);
    expect(find.textContaining('not available yet'), findsNothing);
    await World.tapInView(tester, 'forges-menu Central');
    expect(find.byKey(const ValueKey<String>('forge.removePageToken')), findsNothing);
    await World.tapInView(tester, 'forge.addPageToken');
    expect(
      find.textContaining('no right to push'),
      findsWidgets,
      reason: 'the terminal says what the page token needs',
    );
    // The token is typed and kept: the terminal command ends well.
    opened.single.endsWith(0);
    await World.settle(tester);
    await World.tapInView(tester, 'unlock-done');
    await World.settle(tester);
    expect(terminals, [
      [poreloHost(), 'key', 'set', 'forge.example.org'],
    ]);
    // The token kept by the terminal reads the page; git stays on the key, never switched by the token command.
    expect(forges.entries.single.authentication, 'ssh');
    expect(forges.entries.single.pageToken, isTrue);
    expect(forges.account?.login, 'alice');
    await tester.pumpWidget(const SizedBox());
  });

  // Harm: a page read by token cannot be put back to the key alone, or that takes the forge with it.
  testWidgets('a forge read by a page token says so and stops reading it on request, keeping the forge', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(1280, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final tokens = await _pageTokens();
    final forges = ForgeConnection(tokens, forgeFor: (_, _) => _IdentityForge());
    addTearDown(forges.dispose);
    await forges.addIdentity(name: 'Central', address: 'forge.example.org');
    await forges.addPageToken(forges.entries.single);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ForgePage(forges: forges, usedBy: (_) => [], usedOn: (_) => []),
        ),
      ),
    );
    await World.settle(tester);
    expect(find.textContaining('git by SSH key · page by token'), findsWidgets);
    await World.tapInView(tester, 'forges-menu Central');
    expect(find.byKey(const ValueKey<String>('forge.addPageToken')), findsNothing);
    await World.tapInView(tester, 'forge.removePageToken');
    await World.settle(tester);
    expect(forges.entries.single.pageToken, isFalse);
    expect(forges.connected, isFalse);
    expect(await tokens.read('forge.example.org'), isNull);
    expect(find.textContaining('git by SSH key · page needs a token'), findsWidgets);
    await tester.pumpWidget(const SizedBox());
  });

  // Harm: opening a host forge at its public address bypasses the SSH tunnel.
  testWidgets('a host forge browser operation uses only its confirmed tunnel address', (tester) async {
    tester.view
      ..physicalSize = const Size(1280, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final previous = desk;
    final opened = <List<String>>[];
    desk = Desk.of(
      'linux',
      const {},
      startDetached: (program, arguments) async {
        opened.add([program, ...arguments]);
      },
    );
    addTearDown(() => desk = previous);
    final entry = ForgeEntry(
      id: 'host/first',
      kind: 'forgejo',
      name: 'First forge',
      address: 'public.example.org',
      hostMachine: 'first',
      tunnelAddress: Uri.parse('http://first.localhost:3001/'),
    );
    final forges = ForgeConnection(MemoryForgeTokens())..setHostEntries([entry]);
    addTearDown(forges.dispose);
    await forges.choose(entry);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ForgePage(forges: forges, usedBy: (_) => [], usedOn: (_) => []),
        ),
      ),
    );
    await World.settle(tester);
    await World.tapInView(tester, 'forges-menu First forge');
    await World.tapInView(tester, 'forge.browser');
    expect(opened, [
      ['xdg-open', 'http://first.localhost:3001/'],
    ]);
    for (final address in [
      'http://remote.example.org:3001/',
      'http://person@first.localhost:3001/',
      'http://first.localhost:3001/?credential=value',
      'https://first.localhost:3001/',
    ]) {
      expect(
        ForgeEntry(
          id: 'host/first',
          kind: 'forgejo',
          name: 'First',
          address: 'public.example.org',
          hostMachine: 'first',
          tunnelAddress: Uri.parse(address),
        ).browserAddress,
        isNull,
      );
    }
  });

  // Harm: failed access checks must not erase the last verified repositories.
  test('a failed refresh of a page read by token retains the last confirmed repository list', () async {
    final forge = _IdentityForge()..repositoriesHere.add(_repository);
    final forges = ForgeConnection(await _pageTokens(), forgeFor: (_, _) => forge);
    addTearDown(forges.dispose);
    await forges.addIdentity(name: 'Central', address: 'forge.example.org');
    await forges.addPageToken(forges.entries.single);
    expect(forges.repositories!.map((repository) => repository.fullName), ['acme/api']);
    forge.failRead = true;
    await forges.refresh();
    expect(forges.repositories!.map((repository) => repository.fullName), ['acme/api']);
    expect(forges.problem, isNotNull);
  });
}
