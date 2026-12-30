import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/common.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_model.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/ui/choice_field.dart';
import 'package:porelo_frontend/src/ui/forges_page.dart';

import '../features/support/world.dart';
import '../support/forge_accounts.dart';
import '../support/said.dart' as answers;

const _elsewhere = Machine(name: 'elsewhere', socketPath: '/tmp/world-elsewhere.sock');

/// The github adapter serving a forge at each of [hosts].
AdapterInfo _serving(List<String> hosts, {String adapter = 'github'}) => AdapterInfo(
  adapter: adapter,
  services: const <AdapterService>[
    AdapterService(name: 'review', functions: <String>['read'], credentialKinds: <String>['token']),
  ],
  instances: <AdapterInstance>[for (final host in hosts) AdapterInstance(service: 'review', address: 'https://$host/')],
);

/// The app, with the person's account at github.com on this machine reaching [reached]; [set] changes the machine first.
Future<void> _start(WidgetTester tester, List<ReachedRepository> reached, {void Function()? set}) async {
  await World.startBackend(World.work);
  World.backend
    ..theRecords = [accountAt('https://github.com/')]
    ..sources.reached = reached;
  set?.call();
  await World.startApp(tester);
}

Future<void> _open(WidgetTester tester, String host) async {
  World.shell.goTo(Section.forges);
  await World.settle(tester);
  await World.tapInView(tester, 'forge $host');
}

Finder _row(String name) => find.byKey(ValueKey<String>('repository $name'));

void main() {
  // Harm: a person without an account opens a page that can list nothing, and is not told how to get one.
  testWidgets('a forge without an account says so, opens nothing and offers the sign-in', (tester) async {
    await _start(tester, const [], set: () => World.backend.theRecords = []);
    World.shell.goTo(Section.forges);
    await World.settle(tester);
    expect(find.text('no account'), findsOneWidget);
    await World.tapInView(tester, 'forge github.com');
    expect(World.shell.section, Section.forges);
    await World.tapInView(tester, 'forges-menu github.com');
    expect(find.byKey(const ValueKey<String>('forge.storeToken')), findsOneWidget);
  });

  group('the repositories of a forge', () {
    // Harm: repositories a machine reached before are taken for what it reaches now, or its silence for a forge
    // without any.
    testWidgets('are not shown while the machine is not reached, and the page says why', (tester) async {
      await _start(tester, [reachedAt('github.com', 'acme/api')]);
      await _open(tester, 'github.com');
      expect(_row('acme/api'), findsOneWidget);

      World.backend
        ..absent = const Disconnected('the tunnel is down')
        ..lose();
      await World.settle(tester);

      expect(World.fleet.reachability, isNot(Reachability.connected));
      expect(_row('acme/api'), findsNothing);
      expect(find.textContaining('is not reached, so none of the repositories'), findsOneWidget);
      expect(find.textContaining('serves no repository'), findsNothing);
    });

    // Harm: what a person starts or removes lands on the machine that happens to be shown.
    testWidgets('are read and acted on at the machine the page names, whichever is shown', (tester) async {
      await _start(tester, [reachedAt('github.com', 'acme/here')]);
      World.elsewhere
        ..theAdapters = [
          _serving(['forge.example.org']),
        ]
        ..sources.reached = [reachedAt('forge.example.org', 'acme/there')];
      final here = World.machines.current;
      await World.machines.add(_elsewhere);
      World.machines.select(here);
      await World.settle(tester);
      await _open(tester, 'forge.example.org');

      expect(_row('acme/there'), findsOneWidget);
      expect(World.backend.sources.asked, isEmpty, reason: 'the machine shown is not asked');
      await World.tapInView(tester, 'forge-repository-menu acme/there');
      await World.tapInView(tester, 'repository.default');

      expect(World.elsewhere.inDefault.map((each) => each.upstream), ['https://forge.example.org/acme/there.git']);
      expect(World.backend.inDefault, isEmpty);
      expect(World.machines.current.name, 'elsewhere', reason: 'the work starts where the repository was put');
    });

    // Harm: a forge start opens Default without choosing the entry the machine returned.
    testWidgets('work in Default chooses the forge repository and keeps it when canceled', (tester) async {
      await _start(tester, [reachedAt('github.com', 'acme/utils4j')]);
      await _open(tester, 'github.com');
      await World.tapInView(tester, 'forge-repository-menu acme/utils4j');
      await World.tapInView(tester, 'repository.default');
      await World.tapInView(tester, 'wizard-next');
      final entry = World.backend.inDefault.single;
      expect(entry.upstream, 'https://github.com/acme/utils4j.git');
      final row = find.byKey(Key('default-repository ${entry.name}'));
      expect(row, findsOneWidget);
      final group = find.ancestor(of: row, matching: find.byType(RadioGroup<String>));
      expect(tester.widget<RadioGroup<String>>(group).groupValue, entry.name);
      await World.leaveTheStart(tester);
      expect(World.backend.inDefault.single.name, entry.name);
      expect(World.backend.leftDefault, isEmpty);
    });

    // Harm: a forge start guesses a name instead of using the machine's existing entry.
    testWidgets('work in Default uses the entry name given by the machine', (tester) async {
      await _start(
        tester,
        [reachedAt('github.com', 'acme/utils4j')],
        set: () {
          World.backend.inDefault = const [
            DefaultRepository(name: 'local-tools', upstream: 'https://github.com/acme/utils4j.git', checkout: ''),
          ];
        },
      );
      await _open(tester, 'github.com');
      await World.tapInView(tester, 'forge-repository-menu acme/utils4j');
      await World.tapInView(tester, 'repository.default');
      await World.tapInView(tester, 'wizard-next');
      final row = find.byKey(const Key('default-repository local-tools'));
      expect(row, findsOneWidget);
      final group = find.ancestor(of: row, matching: find.byType(RadioGroup<String>));
      expect(tester.widget<RadioGroup<String>>(group).groupValue, 'local-tools');
      expect(World.backend.addedToDefault, isEmpty);
    });

    // Harm: a sign-in meant for the page's machine stores the token on another one.
    testWidgets('are signed in for at the machine the page names', (tester) async {
      await _start(tester, const []);
      World.elsewhere.theAdapters = [
        _serving(['forge.example.org']),
      ];
      final here = World.machines.current;
      await World.machines.add(_elsewhere);
      World.machines.select(here);
      await World.settle(tester);
      await _open(tester, 'forge.example.org');
      await World.tapInView(tester, 'forges-menu forge.example.org');
      expect(find.text('Sign in on elsewhere…'), findsOneWidget);
    });

    // Harm: a forge whose repositories come late in the machine's list, or were not read, is said to have none.
    testWidgets('are read to the end, and a list that broke off says so instead of none', (tester) async {
      await _start(
        tester,
        [reachedAt('forge.example.org', 'other/one'), reachedAt('github.com', 'acme/api')],
        set: () => World.backend.sources
          ..rows = 1
          ..failing['ForgeRepositoriesPage'] = const Disconnected('the tunnel is down'),
      );
      await _open(tester, 'github.com');
      expect(find.textContaining('serves no repository'), findsNothing);
      expect(find.text('0 repositories'), findsNothing);
      expect(find.textContaining('not read to its end'), findsWidgets);

      World.backend.sources.failing.clear();
      await World.tapInView(tester, 'list-more forge-list');
      expect(_row('acme/api'), findsOneWidget);
      expect(_row('other/one'), findsNothing, reason: 'another forge\'s repository');
    });

    // Harm: repositories on the last page of the machine's list are never seen.
    testWidgets('are read page by page without being asked for', (tester) async {
      await _start(tester, [
        for (var each = 0; each < 5; each++) reachedAt('github.com', 'acme/r$each'),
      ], set: () => World.backend.sources.rows = 2);
      await _open(tester, 'github.com');
      expect(find.text('5 repositories'), findsOneWidget);
      expect(_row('acme/r4'), findsOneWidget);
    });

    // Harm: a refused forge is shown as one with no repositories.
    testWidgets('that the machine was refused are said with the reason, never as none', (tester) async {
      await _start(
        tester,
        const [],
        set: () => World.backend.sources.refusing = const [
          ForgeRefusal(instance: 'https://github.com/', reason: 'vault-locked', detail: ''),
          ForgeRefusal(instance: 'https://forge.example.org/', reason: 'rate-limited', detail: ''),
        ],
      );
      await _open(tester, 'github.com');
      expect(find.textContaining('vault is locked'), findsOneWidget);
      expect(find.textContaining('takes no more questions'), findsNothing, reason: 'another forge\'s refusal');
      expect(find.textContaining('serves no repository'), findsNothing);
    });

    // Harm: a person pushes, or gives up pushing, on a right the forge never named.
    testWidgets('name a right only where the forge says it', (tester) async {
      await _start(tester, [
        reachedAt('github.com', 'acme/yes'),
        reachedAt('github.com', 'acme/no', push: false),
        reachedAt('github.com', 'acme/unsaid', push: null),
      ]);
      await _open(tester, 'github.com');
      Finder says(String name, String words) => find.descendant(of: _row(name), matching: find.text(words));
      expect(says('acme/yes', 'can push'), findsOneWidget);
      expect(says('acme/no', 'read access'), findsOneWidget);
      expect(says('acme/unsaid', 'right to push not said'), findsOneWidget);
    });

    // Harm: a removed menu entry strands a repository in default with no way to stop working on it.
    testWidgets('are taken out of the Default project, others staying, and one of another host is not taken for it', (
      tester,
    ) async {
      Map<String, dynamic> held(String name, String host) => {'name': name, 'upstream': 'https://$host/acme/$name.git'};
      await _start(
        tester,
        [reachedAt('github.com', 'acme/api'), reachedAt('github.com', 'acme/web')],
        set: () {
          World.backend.inDefault = const [
            DefaultRepository(name: 'api', upstream: 'https://github.com/acme/api.git', checkout: ''),
            DefaultRepository(name: 'web', upstream: 'https://other.example.org/acme/web.git', checkout: ''),
          ];
          World.backend.theProjectsItHas.add(
            Project.from(
              answers.said(contract.Project.fromJson, {
                'name': defaultProject,
                'repositories': [held('api', 'github.com'), held('web', 'other.example.org')],
              }),
            ),
          );
        },
      );
      await _open(tester, 'github.com');
      await World.tapInView(tester, 'forge-repository-menu acme/web');
      expect(find.byKey(const ValueKey<String>('repository.default')), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('repository.defaultRemove')), findsNothing);
      await tester.tapAt(Offset.zero);
      await World.settle(tester);
      await World.tapInView(tester, 'forge-repository-menu acme/api');
      await World.tapInView(tester, 'repository.defaultRemove');
      expect(World.backend.inDefault.map((repository) => repository.name), ['web']);
    });

    // Harm: starting work must not remove or double a repository that is already in default.
    testWidgets('already in the Default project are worked on as they stand', (tester) async {
      const held = DefaultRepository(name: 'api', upstream: 'git@github.com:acme/api.git', checkout: '');
      await _start(tester, [reachedAt('github.com', 'acme/api')], set: () => World.backend.inDefault = const [held]);
      await _open(tester, 'github.com');
      await World.tapInView(tester, 'forge-repository-menu acme/api');
      await World.tapInView(tester, 'repository.default');
      expect(World.backend.addedToDefault, isEmpty, reason: 'it is there by its ssh address');
      expect(World.backend.inDefault.map((repository) => repository.name), ['api']);
    });

    // Harm: matching owner and repository names on another forge open the wrong project.
    testWidgets('offer no project of another forge', (tester) async {
      await _start(
        tester,
        [reachedAt('github.com', 'acme/api')],
        set: () => World.backend.theProjectsItHas = [
          Project.from(
            answers.said(contract.Project.fromJson, {
              'name': 'checkout',
              'file': '/srv/checkout/project.yml',
              'repositories': [
                {'name': 'checkout', 'own': true, 'upstream': 'git@other.example.org:acme/api.git'},
              ],
            }),
          ),
        ],
      );
      await _open(tester, 'github.com');
      await World.tapInView(tester, 'forge-repository-menu acme/api');
      expect(find.byKey(const Key('repository.open')), findsOneWidget, reason: 'the menu is open');
      expect(find.byKey(const Key('repository.project')), findsNothing);
    });

    // Harm: the changes waiting for a merge cannot be reached from the repository any more.
    testWidgets('open the changes waiting for it, without a token of this window', (tester) async {
      await _start(
        tester,
        [reachedAt('github.com', 'acme/api')],
        set: () => World.backend
          ..theProjectsItHas = [
            Project.from(
              answers.said(contract.Project.fromJson, {
                'name': 'api',
                'repositories': [
                  {'name': 'api', 'own': true, 'upstream': 'git@github.com:acme/api.git'},
                ],
              }),
            ),
          ]
          ..theGate = GateState(
            mirror: '',
            mode: 'gatekeeping',
            seededFrom: '',
            pending: [
              PendingPush(name: 'plan', commit: 'a' * 40, subject: 'A plan', waiting: 'a minute', at: '', fetch: ''),
            ],
          ),
      );
      await _open(tester, 'github.com');
      await World.tapInView(tester, 'forge-repository-menu acme/api');
      await World.tapInView(tester, 'repository.tools');
      expect(find.byKey(const Key('project-forge-dialog')), findsOneWidget);
      expect(find.byKey(const ValueKey('review-change plan')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });

  // Harm: the adapter is chosen on the machine shown while the row signs in on another, so the account lands in the
  // wrong vault.
  testWidgets('a forge of another machine has its adapter chosen among that machine\'s', (tester) async {
    await _start(tester, const []);
    World.elsewhere
      ..theAdapters = [
        _serving(['forge.example.org']),
        _serving(['forge.example.org'], adapter: 'forgejo'),
      ]
      ..nextCheck = const CredentialChecked(outcome: 'INSTANCE_AMBIGUOUS', detail: 'github and forgejo');
    final here = World.machines.current;
    // A terminal opens on a machine reached by ssh; its own forward is no part of this.
    await World.machines.add(
      const Machine(
        name: 'elsewhere',
        socketPath: '/tmp/world-elsewhere.sock',
        host: 'me@elsewhere',
        remoteSocket: '/run/user/1/porelo/porelod.sock',
      ),
    );
    World.machines.select(here);
    await World.settle(tester);
    World.shell.goTo(Section.forges);
    await World.settle(tester);
    await World.tapInView(tester, 'forges-menu forge.example.org');
    await World.tapInView(tester, 'forge.storeToken');

    final choice = tester
        .widgetList<ChoiceField<dynamic>>(find.byWidgetPredicate((each) => each is ChoiceField))
        .firstWhere((each) => each.id == const Key('connection-forge'));
    expect(choice.choices.map((each) => each.id), const [Key('adapter github'), Key('adapter forgejo')]);
    await World.choose(tester, 'connection-forge', 'adapter forgejo');
    expect(tester.widget<FilledButton>(find.byKey(const Key('wizard-next'))).onPressed, isNotNull);
  });

  // Harm: two adapters fit an address and one is taken by chance, so the account is stored where the forge's never look.
  // Where both only take any host, Porelo answers its own git instead of an ambiguity.
  for (final (answered, checked) in [
    ('an ambiguity', const CredentialChecked(outcome: 'INSTANCE_AMBIGUOUS', detail: 'github and forgejo')),
    (
      'its own git',
      const CredentialChecked(
        outcome: 'NO_CREDENTIAL',
        instance: CredentialInstance(adapter: 'git', address: 'https://forge.example.org/'),
      ),
    ),
  ]) {
    testWidgets('a forge two adapters fit is signed in to by the one chosen by name, answered as $answered', (
      tester,
    ) async {
      await _start(
        tester,
        const [],
        set: () => World.backend
          ..theAdapters = [
            _serving(['forge.example.org']),
            _serving(['forge.example.org'], adapter: 'forgejo'),
          ]
          ..nextCheck = checked,
      );
      World.shell.goTo(Section.forges);
      await World.settle(tester);
      await World.tapInView(tester, 'forges-menu forge.example.org');
      await World.tapInView(tester, 'forge.storeToken');

      expect(World.terminals, isEmpty, reason: 'nothing is stored before the choice');
      final choice = tester
          .widgetList<ChoiceField<dynamic>>(find.byWidgetPredicate((each) => each is ChoiceField))
          .firstWhere((each) => each.id == const Key('connection-forge'));
      expect(choice.value, isNull);
      expect(choice.choices.map((each) => each.id), const [Key('adapter github'), Key('adapter forgejo')]);
      await World.choose(tester, 'connection-forge', 'adapter github');
      final chosen = tester
          .widgetList<ChoiceField<dynamic>>(find.byWidgetPredicate((each) => each is ChoiceField))
          .firstWhere((each) => each.id == const Key('connection-forge'));
      expect(chosen.helper, 'https://forge.example.org/');
    });

    // Harm: a person picks an adapter without knowing for which forge or why, and the account is kept for the wrong one.
    testWidgets('the choice names the forge and why it is asked, answered as $answered', (tester) async {
      await _start(
        tester,
        const [],
        set: () => World.backend
          ..theAdapters = [
            _serving(['forge.example.org']),
            _serving(['forge.example.org'], adapter: 'forgejo'),
          ]
          ..nextCheck = checked,
      );
      World.shell.goTo(Section.forges);
      await World.settle(tester);
      await World.tapInView(tester, 'forges-menu forge.example.org');
      await World.tapInView(tester, 'forge.storeToken');
      tester.view.physicalSize = const Size(390, 844);
      await World.settle(tester);

      final why = find.byKey(const Key('connection-why-asked'));
      expect(
        tester.widget<Text>(why).data,
        allOf(contains('forge.example.org'), contains('Choose which kind of forge')),
      );
      final wizard = tester.getRect(find.byKey(const Key('connection-wizard')));
      expect(wizard.contains(tester.getRect(why).topLeft), isTrue);
      expect(wizard.contains(tester.getRect(why).bottomRight), isTrue);
    });
  }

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
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => forgeMenu(
                context,
                host: 'forge.example.org',
                name: 'forge.example.org',
                address: address,
                chooseAdapter: () async => fail('one adapter fits'),
                open: () {},
                vault:
                    vault ??
                    ForgeTokenVault(
                      machine: Machine.local(),
                      answers: true,
                      backend: named,
                      afterStore: () async => refreshes++,
                      open: (executable, arguments, {int columns = 80, int rows = 24, bool echo = true}) {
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
      await World.tapInView(tester, 'forges-menu forge.example.org');
      return terminals;
    }

    List<String> declares(String id) => [
      'porelo',
      'credentials',
      'declare',
      '--id=$id',
      '--instance=github@https://forge.example.org/',
      '--holder=PERSON',
      '--kind=token',
    ];

    // Harm: the token entered in a form of this interface, or stored by a vault name no credential record names.
    testWidgets('is typed in a terminal on the machine, as a credential of the forge\'s instance', (tester) async {
      final terminals = await pump(tester, 'https://forge.example.org/');
      await World.tapInView(tester, 'forge.storeToken');
      expect(terminals, [declares('token-forge-example-org')]);
      expect(named.checkedNeeds.single.address, 'https://forge.example.org/', reason: 'the machine maps the address');
      expect(find.byType(TextField), findsNothing);
    });

    // Harm: a second record of one instance collides with the first, and neither is used any more.
    testWidgets('replaces the person\'s own record of that instance', (tester) async {
      final own = accountAt('https://forge.example.org/', id: 'from-before');
      named.nextCheck = CredentialChecked(outcome: 'MISSING_VALUE', record: own, instance: own.instance);
      final terminals = await pump(tester, 'https://forge.example.org/');
      await World.tapInView(tester, 'forge.storeToken');
      expect(terminals, [declares('from-before')]);
    });

    // Harm: a third token is added to two that already keep each other from being used.
    testWidgets('is not asked for where two records collide, and both are named', (tester) async {
      named.nextCheck = const CredentialChecked(outcome: 'COLLIDES', collidesWith: ['one-token', 'two-token']);
      final terminals = await pump(tester, 'https://forge.example.org/');
      await World.tapInView(tester, 'forge.storeToken');
      expect(terminals, isEmpty);
      expect(find.textContaining('one-token and two-token'), findsOneWidget);
    });

    // Harm: a person is offered a vault the machine does not have, and reads a failure.
    testWidgets('is not offered where the machine has no vault', (tester) async {
      named.offersOnly({PoreloFunction.gate});
      await pump(tester, 'https://forge.example.org/');
      expect(find.byKey(const ValueKey<String>('forge.storeToken')), findsNothing);
      expect(find.text('Open the forge'), findsOneWidget, reason: 'the menu is open');
    });

    // Harm: the page keeps saying the machine holds no token after one was typed, until a refresh by hand.
    testWidgets('is read again once the terminal is put away, and not before', (tester) async {
      await pump(tester, 'https://forge.example.org/');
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
        final terminals = await pump(tester, 'https://forge.example.org/');
        await World.tapInView(tester, 'forge.storeToken');
        expect(terminals, [signIn]);
        expect(find.byKey(const Key('forge-sign-in-or-paste')), findsNothing);
      });

      // Harm: a sign-in is started where the forge has no client for Porelo, and fails in the browser.
      testWidgets('without a client id the token is pasted, and the page says why', (tester) async {
        signsIn('NO_CLIENT_ID');
        final terminals = await pump(tester, 'https://forge.example.org/');
        await World.tapInView(tester, 'forge.storeToken');
        expect(terminals.single, contains('declare'));
        expect(find.textContaining('No client id is entered'), findsOneWidget);
      });

      // Harm: where the machine cannot say yet, the person is given one way only and stuck when it fails.
      for (final (choice, word) in [('forge-sign-in', 'sign-in'), ('forge-paste-instead', 'declare')]) {
        testWidgets('a sign-in not named yet lets the person choose, and $choice runs $word', (tester) async {
          signsIn('');
          final terminals = await pump(tester, 'https://forge.example.org/');
          await World.tapInView(tester, 'forge.storeToken');
          expect(find.byKey(const Key('forge-sign-in-or-paste')), findsOneWidget);
          expect(terminals, isEmpty);
          await World.tapInView(tester, choice);
          expect(terminals.single, contains(word));
        });
      }
    });

    testWidgets('says why when the machine does not answer', (tester) async {
      await pump(
        tester,
        'https://forge.example.org/',
        vault: ForgeTokenVault(machine: Machine.local(), answers: false, backend: named),
      );
      expect(tester.widget<MenuItemButton>(find.byKey(const ValueKey<String>('forge.storeToken'))).enabled, isFalse);
      expect(find.textContaining('does not answer'), findsOneWidget);
    });
  });
}
