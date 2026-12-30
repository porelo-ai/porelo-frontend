import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/new_connection.dart' show NewCredential;
import 'package:porelo_frontend/src/ui/choice_field.dart';
import 'package:porelo_frontend/src/ui/connection_wizard.dart';

import '../features/support/world.dart' show World;

const _git = AdapterInfo(
  adapter: 'git',
  builtIn: true,
  services: <AdapterService>[
    AdapterService(
      name: 'git',
      functions: <String>['fetch', 'push'],
      credentialKinds: <String>['token', 'ssh-key', 'basic'],
    ),
  ],
);

const _github = AdapterInfo(
  adapter: 'github',
  services: <AdapterService>[
    AdapterService(name: 'review', functions: <String>['read', 'comment'], credentialKinds: <String>['token']),
    AdapterService(name: 'build', functions: <String>['read-status'], credentialKinds: <String>['token', 'header']),
  ],
  instances: <AdapterInstance>[
    AdapterInstance(service: 'review', address: 'https://github.com/', projects: <String>['a-project']),
  ],
);

const _broken = AdapterInfo(adapter: 'broken', refused: 'its describe printed nothing');

/// The wizard of the machine's [adapters], open.
Future<void> _open(
  WidgetTester tester,
  List<AdapterInfo> adapters, {
  Future<CredentialDeclared> Function(NewCredential asked)? check,
  bool forAForge = false,
  String address = '',
}) async {
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            key: const Key('open-wizard'),
            onPressed: () => unawaited(
              askForAConnection(
                context,
                address: address,
                forAForge: forAForge,
                adapters: adapters,
                keys: () async => const <SshKey>[],
                check: check ?? (_) async => throw StateError('no check is asked before the first step is gone'),
                pick: ({initialDirectory, title}) async => null,
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.byKey(const Key('open-wizard')));
  await World.settle(tester);
}

ChoiceField<dynamic> _field(WidgetTester tester, String id) => tester
    .widgetList(find.byWidgetPredicate((each) => each is ChoiceField))
    .map((each) => each as ChoiceField<dynamic>)
    .firstWhere((each) => each.id == Key(id));

List<String> _offered(WidgetTester tester, String id) => [
  for (final each in _field(tester, id).choices) (each.id! as ValueKey<String>).value,
];

bool _nextOffered(WidgetTester tester) =>
    tester.widget<FilledButton>(find.byKey(const Key('wizard-next'))).onPressed != null;

void main() {
  // Harm: an instance is typed blind, and an address nothing serves is declared for.
  testWidgets('the instances the machine names are offered, with another address beside them', (tester) async {
    await _open(tester, const [_git, _github]);

    expect(_offered(tester, 'connection-instance'), ['instance https://github.com/', 'instance-other']);
  });

  // Harm: a person connects a forge through an adapter that serves none, and no repository is ever listed.
  testWidgets('a forge is connected only through an adapter that serves one', (tester) async {
    const registry = AdapterInfo(
      adapter: 'registry',
      services: <AdapterService>[
        AdapterService(name: 'registry', functions: <String>['read'], credentialKinds: <String>['token']),
      ],
      instances: <AdapterInstance>[AdapterInstance(service: 'registry', address: 'https://registry.example.org/')],
    );
    await _open(tester, const [_git, _github, registry], forAForge: true);
    expect(_offered(tester, 'connection-forge'), ['adapter github', 'adapter forgejo']);
    await World.choose(tester, 'connection-forge', 'adapter github');
    expect(find.byKey(const Key('connection-instance')), findsNothing);
    expect(find.byKey(const Key('connection-holder')), findsNothing);
    expect(find.byKey(const Key('connection-kind')), findsNothing);
    expect(_nextOffered(tester), isTrue);
  });

  // Harm: choosing a forge loses the address of the server the person came from.
  testWidgets('a forge is chosen by name and Forgejo keeps the supplied address', (tester) async {
    await _open(tester, const [_git, _github], forAForge: true, address: 'https://forge.example.org:8443/');
    await World.choose(tester, 'connection-forge', 'adapter forgejo');
    expect(
      tester.widget<TextField>(find.byKey(const Key('connection-address'))).controller!.text,
      'https://forge.example.org:8443/',
    );
    expect(_nextOffered(tester), isFalse);
    await tester.tap(find.byKey(const Key('connection-leave')));
    await World.settle(tester);

    await _open(tester, const [_git, _github], forAForge: true);
    expect(_field(tester, 'connection-forge').value, isNull);
  });

  // Harm: an adapter the machine could not describe is offered, and what is declared for it can never work.
  testWidgets('an adapter whose describe was refused is listed with its reason and not offered', (tester) async {
    await _open(tester, const [_git, _github, _broken]);
    await World.choose(tester, 'connection-instance', 'instance-other');

    expect(find.text('broken is not offered: its describe printed nothing'), findsOneWidget);
    expect(_offered(tester, 'connection-adapter'), ['adapter git', 'adapter github']);
  });

  // Harm: an id the machine would refuse is found out at the last step, far from the field.
  testWidgets('an id that breaks the form keeps Next disabled and says why, and a good one lets it through', (
    tester,
  ) async {
    await _open(tester, const [_git, _github]);
    await World.choose(tester, 'connection-instance', 'instance https://github.com/');
    await World.choose(tester, 'connection-kind', 'kind token');
    expect(_nextOffered(tester), isTrue, reason: 'the suggested id is a good one');

    await tester.enterText(find.byKey(const Key('connection-name')), 'Bad.Id');
    await World.settle(tester);
    expect(_nextOffered(tester), isFalse);
    expect(find.textContaining('lower-case'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('connection-name')), 'good-id');
    await World.settle(tester);
    expect(_nextOffered(tester), isTrue);

    await tester.enterText(find.byKey(const Key('connection-name')), '1st');
    await World.settle(tester);
    expect(_nextOffered(tester), isFalse, reason: 'an id begins with a letter');

    await tester.enterText(find.byKey(const Key('connection-name')), 'token-github-com');
    await World.settle(tester);
    expect(_nextOffered(tester), isTrue);
  });

  // Harm: a kind the chosen service does not take is offered, and the machine refuses it only at the check.
  testWidgets('only the kinds the chosen service takes are offered', (tester) async {
    await _open(tester, const [_git, _github]);
    await World.choose(tester, 'connection-instance', 'instance https://github.com/');

    expect(_offered(tester, 'connection-kind'), ['kind token', 'kind header'], reason: 'review and build together');

    await World.choose(tester, 'connection-services', 'service review');
    expect(_offered(tester, 'connection-kind'), ['kind token'], reason: 'review takes a token and nothing else');
    expect(find.text('An ssh key'), findsNothing);
  });

  // Harm: a sign-in is offered where the forge has no client for Porelo, or withheld where it would save a paste.
  for (final (readiness, offered) in [('READY', true), ('', true), ('NO_CLIENT_ID', false)]) {
    testWidgets('a token at an instance whose sign-in is "$readiness" ${offered ? 'offers' : 'does not offer'} it', (
      tester,
    ) async {
      final signingIn = AdapterInfo(
        adapter: 'github',
        services: const <AdapterService>[
          AdapterService(name: 'review', functions: <String>['read', 'sign-in'], credentialKinds: <String>['token']),
        ],
        instances: <AdapterInstance>[
          AdapterInstance(service: 'review', address: 'https://github.com/', signIn: readiness),
        ],
      );
      await _open(tester, [_git, signingIn]);
      await World.choose(tester, 'connection-instance', 'instance https://github.com/');
      await World.choose(tester, 'connection-kind', 'kind token');
      await tester.tap(find.byKey(const Key('wizard-next')));
      await World.settle(tester);

      expect(_offered(tester, 'connection-way').contains('way-sign-in'), offered);
      expect(_offered(tester, 'connection-way'), contains('way-vault'), reason: 'pasting stays a way');
    });
  }

  // Harm: an ssh key for a forge's git cannot be made, since git is served by Porelo's own adapter, not the forge's.
  testWidgets('a forge instance with git addresses takes an ssh key, for git alone too', (tester) async {
    const forge = AdapterInfo(
      adapter: 'github',
      services: <AdapterService>[
        AdapterService(name: 'review', functions: <String>['read'], credentialKinds: <String>['token']),
      ],
      gitAddresses: <String>['https://github.com/', 'ssh://git@github.com/'],
      instances: <AdapterInstance>[AdapterInstance(service: 'review', address: 'https://github.com/')],
    );
    await _open(tester, const [_git, forge]);
    await World.choose(tester, 'connection-instance', 'instance https://github.com/');

    expect(_offered(tester, 'connection-kind'), containsAll(<String>['kind token', 'kind ssh-key']));
    expect(_offered(tester, 'connection-services'), contains('service git'));
    await World.choose(tester, 'connection-services', 'service git');
    expect(_offered(tester, 'connection-kind'), contains('kind ssh-key'));
  });

  // Harm: a part below the server is dropped, and the credential covers the whole instance.
  testWidgets('an address with a part below the server is not taken, and the field says where that part goes', (
    tester,
  ) async {
    await _open(tester, const [_git, _github]);
    await World.choose(tester, 'connection-instance', 'instance-other');
    await World.choose(tester, 'connection-adapter', 'adapter github');
    await tester.enterText(find.byKey(const Key('connection-address')), 'https://gitlab.example/acme/');
    await World.settle(tester);

    expect(find.textContaining('goes into the next field'), findsOneWidget);
    expect(_nextOffered(tester), isFalse);
  });

  // Harm: a sign-in is offered for a narrower credential than it stores, a whole-instance token of the person.
  testWidgets('a sign-in is not offered for a credential narrowed to one service', (tester) async {
    const signingIn = AdapterInfo(
      adapter: 'github',
      services: <AdapterService>[
        AdapterService(name: 'review', functions: <String>['read', 'sign-in'], credentialKinds: <String>['token']),
      ],
      instances: <AdapterInstance>[AdapterInstance(service: 'review', address: 'https://github.com/', signIn: 'READY')],
    );
    await _open(tester, const [_git, signingIn]);
    await World.choose(tester, 'connection-instance', 'instance https://github.com/');
    await World.choose(tester, 'connection-services', 'service review');
    await World.choose(tester, 'connection-kind', 'kind token');
    await tester.tap(find.byKey(const Key('wizard-next')));
    await World.settle(tester);

    expect(_offered(tester, 'connection-way'), isNot(contains('way-sign-in')));
  });

  // Harm: a kind chosen for one service stays chosen when the person narrows to a service that does not take it.
  testWidgets('narrowing to a service that does not take the chosen kind drops the kind and Next', (tester) async {
    await _open(tester, const [_git, _github]);
    await World.choose(tester, 'connection-instance', 'instance https://github.com/');
    await World.choose(tester, 'connection-kind', 'kind header');
    await tester.enterText(find.byKey(const Key('connection-header')), 'X-Token');
    await World.settle(tester);
    expect(_nextOffered(tester), isTrue);

    await World.choose(tester, 'connection-services', 'service review');

    expect(_field(tester, 'connection-kind').value, isNull);
    expect(_nextOffered(tester), isFalse);
  });

  // Harm: a credential that collides with one already there, or acts as another account, can be added anyway, and
  // the person learns of it only when the machine picks one of the two.
  for (final (outcome, said) in [
    ('COLLIDES', 'token-github-com-old'),
    ('ACCOUNT_DIFFERS', 'belongs to the account someone-else'),
    ('INSTANCE_UNKNOWN', 'There is no server of that kind at this address'),
  ]) {
    testWidgets('a check answering $outcome says so, names what it found, and cannot be added', (tester) async {
      await _open(
        tester,
        const [_git, _github],
        check: (asked) async => CredentialDeclared(
          record: CredentialRecord(id: asked.id, instance: asked.instance, kind: asked.kind),
          outcome: outcome,
          collidesWith: 'token-github-com-old',
          identity: 'someone-else',
        ),
      );
      await World.choose(tester, 'connection-instance', 'instance https://github.com/');
      await World.choose(tester, 'connection-kind', 'kind token');
      await tester.tap(find.byKey(const Key('wizard-next')));
      await World.settle(tester);
      await World.choose(tester, 'connection-way', 'way-vault');
      await tester.tap(find.byKey(const Key('wizard-next')));
      await World.settle(tester);

      expect(tester.widget<Text>(find.byKey(const Key('connection-check-refusal'))).data, contains(said));
      expect(tester.widget<FilledButton>(find.byKey(const Key('connection-add'))).onPressed, isNull);
    });
  }

  // Harm: only forges can be given a credential, and a model provider, a Matrix transport or a Maven repository is
  // left to a file the person writes by hand.
  for (final (adapter, service, kinds) in [
    ('anthropic', 'model', <String>['api-key']),
    ('matrix', 'transport', <String>['token']),
    ('maven', 'repository', <String>['basic', 'header']),
  ]) {
    testWidgets('an instance of $adapter is offered with the kinds its $service takes', (tester) async {
      final other = AdapterInfo(
        adapter: adapter,
        services: <AdapterService>[
          AdapterService(name: service, functions: const <String>['read'], credentialKinds: kinds),
        ],
        instances: <AdapterInstance>[AdapterInstance(service: service, address: 'https://$adapter.example.org/')],
      );
      await _open(tester, [_git, other]);
      await World.choose(tester, 'connection-instance', 'instance https://$adapter.example.org/');

      expect(_offered(tester, 'connection-kind'), [for (final each in kinds) 'kind $each']);
    });
  }

  // Harm: a basic credential reaches the daemon without its user, and every request it signs is refused.
  testWidgets('a basic credential carries its account as the user the daemon signs with', (tester) async {
    NewCredential? checked;
    await _open(
      tester,
      const [_git, _github],
      check: (asked) async {
        checked = asked;
        return CredentialDeclared(
          record: CredentialRecord(id: asked.id, instance: asked.instance, kind: asked.kind),
        );
      },
    );
    await World.choose(tester, 'connection-instance', 'instance-other');
    await World.choose(tester, 'connection-adapter', 'adapter git');
    await tester.enterText(find.byKey(const Key('connection-address')), 'https://git.example.org/');
    await World.settle(tester);
    await World.choose(tester, 'connection-kind', 'kind basic');
    await tester.enterText(find.byKey(const Key('connection-account')), 'ada');
    await World.settle(tester);
    await tester.tap(find.byKey(const Key('wizard-next')));
    await World.settle(tester);
    await World.choose(tester, 'connection-way', 'way-vault');
    await tester.tap(find.byKey(const Key('wizard-next')));
    await World.settle(tester);

    expect(checked?.parameters, {'user': 'ada'});
    expect(checked?.account, 'ada');
  });
}
