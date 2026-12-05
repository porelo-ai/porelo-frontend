import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/core_credentials.dart';
import 'package:porelo_frontend/src/app/device_key.dart';
import 'package:porelo_frontend/src/app/forge.dart';
import 'package:porelo_frontend/src/app/forge_connection.dart';
import 'package:porelo_frontend/src/app/host_token_sources.dart';
import 'package:porelo_frontend/src/app/organization_source.dart';
import 'package:porelo_frontend/src/ui/organization_access_dialogs.dart';

import '../features/support/world.dart' show FakeBackend, FakeForge, World;

void main() {
  Future<BuildContext> page(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (here) {
            context = here;
            return const Scaffold();
          },
        ),
      ),
    );
    return context;
  }

  // Harm: a bare forge URL throws an Error past the change handler and leaves organization changes busy forever.
  testWidgets('an incomplete repository address refuses before any vault or token access', (tester) async {
    final context = await page(tester);
    final backend = FakeBackend([]);
    final tokens = _CountingTokens();
    final forges = ForgeConnection(tokens);
    addTearDown(forges.dispose);
    for (final repository in [
      'https://forge.example.org',
      'https://forge.example.org/acme',
      'ssh://git@forge.example.org',
    ]) {
      await expectLater(
        prepareOrganizationForge(
          context,
          repository,
          forges,
          localBackend: backend,
          deviceKeys: MemoryDeviceKeyStore(),
        ),
        throwsA(isA<OrganizationRefused>()),
      );
    }
    expect(backend.storeAsked, isEmpty);
    expect(tokens.reads, 0);
  });

  // Harm: the token a machine is given is looked for in the selected machine's vault, while Porelo hands on this
  // computer's: the person is told none is kept, or shown another machine's declaration.
  test("this computer's declarations are read from its own vault, whatever machine is selected", () async {
    final backend = FakeBackend([])
      ..theStoreIs = const VaultState(vault: '/vault', exists: true, readable: true, credentials: []);
    backend.theRecords = const [
      CredentialRecord(
        id: 'org-token',
        instance: CredentialInstance(adapter: 'github', address: 'https://github.com/', path: 'porelo-ai/'),
        kind: 'token',
        source: 'VAULT',
        present: true,
      ),
    ];
    final held = await readThisComputersDeclarations(localBackend: backend);
    expect(held.map((each) => each.id), ['org-token']);
  });

  // Harm: this computer's Porelo not answering reads as a vault without a token, and the person is told to sign in
  // somewhere when the cause is a daemon that does not answer.
  test("this computer's Porelo not answering is said as that, never as no declarations", () async {
    final backend = _UnansweringBackend();
    await expectLater(
      readThisComputersDeclarations(localBackend: backend),
      throwsA(isA<DeclarationsUnread>().having((unread) => unread.words, 'words', contains('did not answer'))),
    );
  });

  // Harm: a preview or a canceled comparison records a key; a failed confirmation is treated as trusted.
  testWidgets('trust records only after a deliberate comparison and keeps an exit 70 refusal open', (tester) async {
    final context = await page(tester);
    final fingerprint = 'SHA256:${List.filled(43, 'A').join()}';
    final calls = <List<String>>[];
    var recordCode = 70;
    final core = CoreCredentials(
      run: (_, arguments, {inDirectory, environment = const {}, input}) async {
        calls.add(arguments);
        final writing = arguments.any((argument) => argument.startsWith('--fingerprint='));
        return (
          code: writing ? recordCode : 0,
          out: jsonEncode(
            writing
                ? {
                    'host': 'forge.example.org',
                    'recorded': {'type': 'ssh-ed25519', 'fingerprint': fingerprint},
                  }
                : {
                    'host': 'forge.example.org',
                    'keys': [
                      {'type': 'ssh-ed25519', 'fingerprint': fingerprint},
                    ],
                    'known': false,
                  },
          ),
          err: '',
        );
      },
    );
    bool? trusted;
    unawaited(trustOrganizationForge(context, 'forge.example.org', core: core).then((value) => trusted = value));
    await World.settle(tester);
    expect(calls, hasLength(1));
    await tester.tap(find.text('Cancel'));
    await World.settle(tester);
    expect(trusted, false);
    expect(calls, hasLength(1), reason: 'cancel must record nothing');
    unawaited(trustOrganizationForge(context, 'forge.example.org', core: core).then((value) => trusted = value));
    await World.settle(tester);
    await tester.tap(find.text('Trust it'));
    await World.settle(tester);
    expect(find.text('Cancel'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Trust it')).onPressed, isNull);
    expect(trusted, false, reason: 'an unconfirmed recording must not complete the dialog as trusted');
    await tester.tap(find.text('Cancel'));
    await World.settle(tester);
    recordCode = 0;
    unawaited(trustOrganizationForge(context, 'forge.example.org', core: core).then((value) => trusted = value));
    await World.settle(tester);
    await tester.tap(find.text('Trust it'));
    await World.settle(tester);
    expect(trusted, true);
    expect(calls.last, ['credentials', 'trust-host', 'forge.example.org', '--fingerprint=$fingerprint', '--json']);
  });

  // Harm: a shut vault is treated as empty and a token is read or handed over before the person opens it.
  testWidgets('a shut vault asks first and cancel hands over no token', (tester) async {
    final context = await page(tester);
    final backend = FakeBackend([])
      ..theStoreIs = const VaultState(vault: '/vault', exists: true, readable: false, credentials: []);
    final tokens = _CountingTokens();
    await tokens.write('forge.example.org', 'private-test-token');
    final forges = ForgeConnection(tokens);
    addTearDown(forges.dispose);
    var puts = 0;
    final core = CoreCredentials(
      run: (_, _, {inDirectory, environment = const {}, input}) async {
        puts++;
        return (code: 0, out: '{}', err: '');
      },
    );
    Object? failure;
    unawaited(
      prepareOrganizationForge(
        context,
        'git@forge.example.org:acme/access.git',
        forges,
        localBackend: backend,
        deviceKeys: MemoryDeviceKeyStore(),
        core: core,
      ).catchError((Object error) {
        failure = error;
      }),
    );
    await World.settle(tester);
    expect(find.byKey(const Key('vault-act')), findsOneWidget);
    expect(tokens.reads, 0, reason: 'the vault decision precedes even reading the token');
    expect(puts, 0);
    await tester.tap(find.text('Cancel'));
    await World.settle(tester);
    expect(failure, isNotNull);
    expect(tokens.reads, 0);
    expect(puts, 0);
  });

  group('a forge whose credential for the person holds no token', () {
    const where = 'https://forge.example.org/acme/';
    CredentialRecord held({required String source, required String location, String id = 'forge-work'}) =>
        CredentialRecord(
          id: id,
          instance: const CredentialInstance(adapter: 'github', address: 'https://forge.example.org/', path: 'acme/'),
          kind: 'token',
          source: source,
          location: location,
        );

    // Harm: a person told "check that credential" knows neither which one, nor where it is, nor what to do.
    for (final (source, location, said, next) in const [
      (
        'ENVIRONMENT',
        'FORGE_TOKEN',
        'the variable FORGE_TOKEN',
        'Set FORGE_TOKEN for the porelod service and for this window',
      ),
      ('FILE', '/keys/forge', 'the file /keys/forge', 'Put the token in /keys/forge'),
    ]) {
      testWidgets('it says the credential, $said and what to do, with no dialog and nothing declared', (tester) async {
        final context = await page(tester);
        final backend = _Machine()
          ..theStoreIs = const VaultState(vault: '/vault', exists: true, readable: true, credentials: [])
          ..theRecords = [held(source: source, location: location)];
        final tokens = _CountingTokens();
        final forges = ForgeConnection(tokens);
        addTearDown(forges.dispose);

        await expectLater(
          prepareOrganizationForge(
            context,
            'https://forge.example.org/acme/access.git',
            forges,
            localBackend: backend,
            deviceKeys: MemoryDeviceKeyStore(),
          ),
          throwsA(
            isA<OrganizationRefused>()
                .having((it) => it.words, 'names the credential', contains('forge-work'))
                .having((it) => it.words, 'names the address', contains(where))
                .having((it) => it.words, 'names where', contains(said))
                .having((it) => it.words, 'says what to do', contains(next))
                .having((it) => it.words, 'says where to forget it', contains('under Credentials'))
                .having((it) => it.words, 'no unexplained word', isNot(contains('declared'))),
          ),
        );
        await World.settle(tester);
        expect(find.byType(AlertDialog), findsNothing, reason: 'there is no declaration to change and confirm');
        expect(backend.declared, isEmpty);
        expect(tokens.reads, 0);
      });
    }

    // Harm: a vault credential that is merely not there yet is refused, though the kept token could be handed on.
    testWidgets('a vault credential whose value is missing is handed the kept token', (tester) async {
      final context = await page(tester);
      final backend = _Machine()
        ..theStoreIs = const VaultState(vault: '/vault', exists: true, readable: true, credentials: [])
        ..theRecords = [held(source: 'VAULT', location: '', id: 'ada-forge-example-org')];
      final tokens = _CountingTokens();
      await tokens.write('forge.example.org', 'private-test-token');
      final forges = ForgeConnection(tokens, forgeFor: (_, _) => _Ada());
      addTearDown(forges.dispose);
      final calls = <List<String>>[];

      await prepareOrganizationForge(
        context,
        'https://forge.example.org/acme/access.git',
        forges,
        localBackend: backend,
        deviceKeys: MemoryDeviceKeyStore(),
        core: _storing(backend, calls),
      );

      expect(calls, hasLength(1));
    });
  });

  // Harm: the address may carry a password, which must not reach a dialog; and a person is not told what to write.
  testWidgets('an address it cannot read is refused with the forms it can, and is not repeated', (tester) async {
    final context = await page(tester);
    final tokens = _CountingTokens();
    final forges = ForgeConnection(tokens);
    addTearDown(forges.dispose);
    await expectLater(
      prepareOrganizationForge(
        context,
        'https://someone:private-word@forge.example.org/acme/access.git',
        forges,
        localBackend: FakeBackend([]),
        deviceKeys: MemoryDeviceKeyStore(),
      ),
      throwsA(
        isA<OrganizationRefused>()
            .having((it) => it.words, 'says the forms', contains('git@'))
            .having((it) => it.words, 'never repeats it', isNot(contains('private-word')))
            .having((it) => it.words, 'no unexplained word', isNot(contains('declared'))),
      ),
    );
  });

  // Harm: a kept vault token is overwritten, a token goes to another forge, or a claimed put is never observed.
  testWidgets('only a missing local forge token is stored and the machine is asked again', (tester) async {
    final context = await page(tester);
    final backend = _Machine()
      ..theStoreIs = const VaultState(vault: '/vault', exists: true, readable: true, credentials: []);
    final tokens = _CountingTokens();
    await tokens.write('forge.example.org', 'private-test-token');
    final forges = ForgeConnection(tokens, forgeFor: (_, _) => _Ada());
    addTearDown(forges.dispose);
    final calls = <List<String>>[];
    final core = _storing(backend, calls);
    await prepareOrganizationForge(
      context,
      'git@forge.example.org:acme/access.git',
      forges,
      localBackend: backend,
      deviceKeys: MemoryDeviceKeyStore(),
      core: core,
    );
    expect(calls.single, [
      'credentials',
      'declare',
      '--id=ada-forge-example-org',
      '--instance=github@https://forge.example.org/',
      '--holder=PERSON',
      '--account=ada',
      '--kind=token',
      '--json',
    ]);
    expect(backend.needs, hasLength(2), reason: 'asked, stored, asked again');
    final reads = tokens.reads;
    await prepareOrganizationForge(
      context,
      'git@forge.example.org:acme/access.git',
      forges,
      localBackend: backend,
      deviceKeys: MemoryDeviceKeyStore(),
      core: core,
    );
    expect(calls, hasLength(1), reason: 'an existing token must never be replaced by the keychain token');
    expect(tokens.reads, reads);
  });

  group("the planner's forge", () {
    // Harm: what the planner names as its forge, coming over its connection, steers the token to another host's
    // vault entry or reaches the vault before it is understood.
    testWidgets('anything but an https origin alone is refused before a vault or a token is touched', (tester) async {
      final context = await page(tester);
      final backend = FakeBackend([]);
      final tokens = _CountingTokens();
      final forges = ForgeConnection(tokens);
      addTearDown(forges.dispose);
      for (final origin in [
        'http://github.com',
        'HTTPS://github.com',
        'github.com',
        'https://github.com/porelo-ai',
        'https://github.com/porelo-ai/porelo-project',
        'https://user@github.com',
        'https://github.com:8443',
        'https://github.com:443',
        'https://github.com:',
        'https://github.com/?a=b',
        'https://github.com/#x',
        'https://github.com.',
        'https://',
      ]) {
        await expectLater(
          prepareForgeForBlock(context, origin, forges, localBackend: backend, deviceKeys: MemoryDeviceKeyStore()),
          throwsA(isA<OrganizationRefused>()),
          reason: origin,
        );
      }
      expect(backend.storeAsked, isEmpty);
      expect(tokens.reads, 0);
    });

    // Harm: the token goes to an instance of another forge than the one asked, or one already kept is overwritten.
    testWidgets("the kept token lands as a credential of the forge's own instance, once", (tester) async {
      final context = await page(tester);
      final backend = _Machine()
        ..theStoreIs = const VaultState(vault: '/vault', exists: true, readable: true, credentials: []);
      final tokens = _CountingTokens();
      await tokens.write('github.com', 'private-test-token');
      final forges = ForgeConnection(tokens, forgeFor: (_, _) => _Ada());
      addTearDown(forges.dispose);
      final calls = <List<String>>[];
      final core = _storing(backend, calls);
      for (final origin in ['https://github.com', 'https://GitHub.com/']) {
        await prepareForgeForBlock(
          context,
          origin,
          forges,
          localBackend: backend,
          deviceKeys: MemoryDeviceKeyStore(),
          core: core,
        );
      }
      expect(calls.single, contains('--instance=github@https://github.com/'));
      expect(calls.single, contains('--id=ada-github-com'));
    });

    // Harm: the planner's ask, which names only the forge, takes a credential the person made for another source.
    testWidgets('a credential naming another source is refused in words and left as it is', (tester) async {
      final context = await page(tester);
      final backend = _Machine()
        ..theStoreIs = const VaultState(vault: '/vault', exists: true, readable: true, credentials: [])
        ..theRecords = const [
          CredentialRecord(
            id: 'gh-token',
            instance: CredentialInstance(adapter: 'github', address: 'https://github.com/'),
            kind: 'token',
            source: 'ENVIRONMENT',
            location: 'GH_TOKEN',
          ),
        ];
      final tokens = _CountingTokens();
      await tokens.write('github.com', 'private-test-token');
      final forges = ForgeConnection(tokens);
      addTearDown(forges.dispose);
      await expectLater(
        prepareForgeForBlock(
          context,
          'https://github.com',
          forges,
          localBackend: backend,
          deviceKeys: MemoryDeviceKeyStore(),
        ),
        throwsA(isA<OrganizationRefused>().having((it) => it.words, 'words', contains('GH_TOKEN'))),
      );
      await World.settle(tester);
      expect(find.byType(AlertDialog), findsNothing);
      expect(backend.declared, isEmpty);
      expect(tokens.reads, 0);
    });
  });
}

class _CountingTokens extends MemoryForgeTokens {
  int reads = 0;

  @override
  Future<String?> read(String forge) {
    reads++;
    return super.read(forge);
  }
}

class _UnansweringBackend extends FakeBackend {
  _UnansweringBackend() : super([]);

  @override
  Future<VaultState> credentials() async => throw const VarlinkDisconnected('the socket was closed');
}

class _Ada extends FakeForge {
  @override
  Future<ForgeAccount> whoAmI() async => const ForgeAccount('ada');
}

/// A machine that answers a need from the credentials it holds, as the daemon does, at the forge's own instance.
class _Machine extends FakeBackend {
  _Machine() : super([]);

  /// Every need it was asked about, in order.
  final needs = <CredentialNeed>[];

  @override
  Future<CredentialChecked> credentialCheck(CredentialNeed need) async {
    needs.add(need);
    final uri = Uri.parse(need.address);
    final at = 'https://${uri.host.toLowerCase()}${uri.hasPort ? ':${uri.port}' : ''}/';
    final instance = CredentialInstance(adapter: 'github', address: at);
    final found = theRecords.where((each) => each.kind == need.kind && each.instance.address == at).toList();
    if (found.isEmpty) return CredentialChecked(outcome: 'NO_CREDENTIAL', instance: instance);
    return CredentialChecked(
      outcome: found.first.present ? 'READY' : 'MISSING_VALUE',
      instance: instance,
      record: found.first,
    );
  }
}

/// Porelo's `credentials declare` for a token, which stores it and records it, and the arguments it was run with.
CoreCredentials _storing(_Machine machine, List<List<String>> calls) => CoreCredentials(
  run: (_, arguments, {inDirectory, environment = const {}, input}) async {
    calls.add(arguments);
    expect(input, 'private-test-token');
    final id = arguments.firstWhere((each) => each.startsWith('--id=')).substring('--id='.length);
    final at = arguments.firstWhere((each) => each.startsWith('--instance=')).substring('--instance=github@'.length);
    machine.theRecords = [
      ...machine.theRecords.where((each) => each.id != id),
      CredentialRecord(
        id: id,
        instance: CredentialInstance(adapter: 'github', address: at),
        kind: 'token',
        source: 'VAULT',
        protected: true,
        present: true,
      ),
    ];
    return (code: 0, out: '{"id":"$id","stored":true,"confirmed":true}', err: '');
  },
);
