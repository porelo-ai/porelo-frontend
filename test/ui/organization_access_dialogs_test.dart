import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/core_credentials.dart';
import 'package:porelo_frontend/src/app/device_key.dart';
import 'package:porelo_frontend/src/app/host_token_sources.dart';
import 'package:porelo_frontend/src/app/organization_source.dart';
import 'package:porelo_frontend/src/ui/organization_access_dialogs.dart';
import 'package:xterm/xterm.dart' show TerminalView;

import '../features/support/world.dart' show FakeBackend, FakeTerminal, World;
import '../support/sent_semantics.dart';

/// What the open terminal shows, without its empty rows.
String _drawn(WidgetTester tester) {
  final lines = tester.widget<TerminalView>(find.byType(TerminalView)).terminal.buffer.lines;
  return [for (var row = 0; row < lines.length; row++) lines[row].getText().trimRight()]
      .where((line) => line.isNotEmpty)
      .join('\n');
}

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

  // Harm: a token typed before `porelo-client` could turn the echo off stands readable in the window.
  for (final (secrets, waits) in [
    (null, 'Waiting for your token.'),
    ('/home/alice/keys.kdbx', 'Waiting for the password.'),
  ]) {
    testWidgets('the terminal for a read draws nothing typed and says "$waits"', (tester) async {
      final context = await page(tester);
      late FakeTerminal terminal;
      bool? echoes;
      final asked = askForgeTokenHere(
        context,
        ['org', 'show'],
        secrets: secrets,
        open: (executable, arguments, {int columns = 80, int rows = 24, bool echo = true}) {
          echoes = echo;
          return terminal = FakeTerminal([executable, ...arguments]);
        },
      );
      await World.settle(tester);
      expect(echoes, isFalse);
      expect(find.text(waits), findsOneWidget);
      expect(find.textContaining('used for this one read, and nothing keeps it.'), findsOneWidget);
      await terminal.close();
      await World.settle(tester);
      await tester.tap(find.byKey(const Key('unlock-done')));
      await World.settle(tester);
      expect((await asked)?.code, isNot(0));
    });
  }

  // Harm: the terminal of a change speaks of a read, or its answer is lost and the change is taken for one not made.
  for (final secrets in [null, '/home/alice/keys.kdbx']) {
    testWidgets('the terminal for a change says so${secrets == null ? '' : ' with KeePassXC'}', (tester) async {
      final context = await page(tester);
      late FakeTerminal terminal;
      const command = ['identity', 'renew', '--base', '56420b3', '--id', 'renew-1'];
      final asked = askForgeTokenHere(
        context,
        command,
        changes: true,
        secrets: secrets,
        open: (executable, arguments, {int columns = 80, int rows = 24, bool echo = true}) =>
            terminal = FakeTerminal([executable, ...arguments]),
      );
      await World.settle(tester);
      expect(find.textContaining('used for this one change, and nothing keeps it.'), findsOneWidget);
      expect(find.textContaining('one read'), findsNothing);
      expect(terminal.command.join(' '), contains('--id'));
      final said = jsonEncode({'id': 'renew-1', 'words': 'w' * 200});
      terminal.prints('Forge token: \r\n$said\r\n');
      await World.settle(tester);
      terminal.endsWith(0);
      await World.settle(tester);
      expect(_drawn(tester), 'Forge token:', reason: 'the answer is for the window, not for the person');
      await tester.tap(find.byKey(const Key('unlock-done')));
      await World.settle(tester);
      expect(await asked, (code: 0, answer: said));
    });
  }

  // Harm: a person reads the program's JSON and an exit code in place of why the forge refused.
  for (final (last, below, stays) in [
    (
      jsonEncode({'reason': 'forge-token-needed', 'words': 'The forge refused this token.', 'revision': null}),
      'The forge refused this token.',
      'Forge token:',
    ),
    (
      'ssh: no route to host',
      'The session ended with 77. What it said is above.',
      'Forge token:\nssh: no route to host',
    ),
  ]) {
    testWidgets('a refused token ends with "$below"', (tester) async {
      final context = await page(tester);
      late FakeTerminal terminal;
      final asked = askForgeTokenHere(
        context,
        ['org', '--refresh'],
        open: (executable, arguments, {int columns = 80, int rows = 24, bool echo = true}) =>
            terminal = FakeTerminal([executable, ...arguments]),
      );
      await World.settle(tester);
      terminal.prints('Forge token: \r\n$last\r\n');
      await World.settle(tester);
      terminal.endsWith(77);
      await World.settle(tester);
      expect(_drawn(tester), stays);
      expect(tester.widget<Text>(find.byKey(const Key('unlock-ended'))).data, below);
      await tester.tap(find.byKey(const Key('unlock-done')));
      await World.settle(tester);
      expect(await asked, (code: 77, answer: last.startsWith('{') ? last : null));
    });
  }

  // Harm: a bare forge URL throws an Error past the change handler and leaves organization changes busy forever.
  testWidgets('an incomplete repository address refuses before any vault or token access', (tester) async {
    final context = await page(tester);
    final backend = FakeBackend([]);
    for (final repository in [
      'https://forge.example.org',
      'https://forge.example.org/acme',
      'ssh://git@forge.example.org',
    ]) {
      await expectLater(
        prepareOrganizationForge(context, repository, localBackend: backend, deviceKeys: MemoryDeviceKeyStore()),
        throwsA(isA<OrganizationRefused>()),
      );
    }
    expect(backend.storeAsked, isEmpty);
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

  // Harm: a shut vault is treated as empty and a token is typed before the person opens it.
  testWidgets('a shut vault asks first and cancel opens no terminal for a token', (tester) async {
    final context = await page(tester);
    final backend = FakeBackend([])
      ..theStoreIs = const VaultState(vault: '/vault', exists: true, readable: false, credentials: []);
    final terminals = _Terminals();
    Object? failure;
    unawaited(
      prepareOrganizationForge(
        context,
        'git@forge.example.org:acme/access.git',
        localBackend: backend,
        deviceKeys: MemoryDeviceKeyStore(),
        open: terminals.open,
      ).catchError((Object error) {
        failure = error;
      }),
    );
    await World.settle(tester);
    expect(find.byKey(const Key('vault-act')), findsOneWidget);
    expect(tester.namelessButtons, isEmpty, reason: 'a screen reader says the lock by its name');
    await tester.tap(find.text('Cancel'));
    await World.settle(tester);
    expect(failure, isA<OrganizationRefused>());
    expect(terminals.opened, isEmpty);
  });

  group('a forge whose credential for the person holds no token', () {
    const where = 'https://forge.example.org/acme/';
    CredentialRecord held({required String source, required String location, String id = 'forge-work'}) =>
        CredentialRecord(
          id: id,
          instance: const CredentialInstance(adapter: 'github', address: 'https://forge.example.org/', path: 'acme/'),
          holder: CredentialHolder.person,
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

        await expectLater(
          prepareOrganizationForge(
            context,
            'https://forge.example.org/acme/access.git',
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
      });
    }

    // Harm: a vault credential that is merely not there yet is refused, or stored a second time beside itself.
    testWidgets('a vault credential whose value is missing is typed again under its own id', (tester) async {
      final context = await page(tester);
      final backend = _Machine()
        ..theStoreIs = const VaultState(vault: '/vault', exists: true, readable: true, credentials: [])
        ..theRecords = [held(source: 'VAULT', location: '', id: 'my-own-token')];
      final terminals = _Terminals(backend);
      final asked = _Asked(
        prepareOrganizationForge(
          context,
          'https://forge.example.org/acme/access.git',
          localBackend: backend,
          deviceKeys: MemoryDeviceKeyStore(),
          open: terminals.open,
        ),
      );
      await World.settle(tester);
      await terminals.end(tester, 0);
      expect(asked.ended, isTrue);
      expect(asked.failure, isNull);
      expect(terminals.opened.single.command, contains('--id=my-own-token'));
      expect(backend.theRecords.map((each) => each.id), ['my-own-token']);
    });
  });

  // Harm: the address may carry a password, which must not reach a dialog; and a person is not told what to write.
  testWidgets('an address it cannot read is refused with the forms it can, and is not repeated', (tester) async {
    final context = await page(tester);
    await expectLater(
      prepareOrganizationForge(
        context,
        'https://someone:private-word@forge.example.org/acme/access.git',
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

  // Harm: the token is typed into this program, stands on a command line, or is asked for again once it is stored.
  testWidgets('a missing token is typed at the prompt of Porelo alone, and the machine is asked again', (tester) async {
    final context = await page(tester);
    final backend = _Machine()
      ..theStoreIs = const VaultState(vault: '/vault', exists: true, readable: true, credentials: []);
    final terminals = _Terminals(backend);
    Future<void> prepare() => prepareOrganizationForge(
      context,
      'git@forge.example.org:acme/access.git',
      localBackend: backend,
      deviceKeys: MemoryDeviceKeyStore(),
      open: terminals.open,
    );
    final asked = _Asked(prepare());
    await World.settle(tester);
    expect(find.byKey(const Key('unlock-terminal')), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(terminals.opened.single.command, [
      'porelo',
      'credentials',
      'declare',
      '--id=token-forge-example-org',
      '--instance=github@https://forge.example.org/',
      '--holder=PERSON',
      '--kind=token',
    ]);
    expect(backend.needs, hasLength(1), reason: 'nothing goes on while the terminal is open');
    await terminals.end(tester, 0);
    expect(asked.ended, isTrue);
    expect(asked.failure, isNull);
    expect(backend.needs, hasLength(2), reason: 'asked, stored, asked again');
    await prepare();
    expect(terminals.opened, hasLength(1), reason: 'a token that is there is not asked for again');
  });

  // Harm: the organization is made though Porelo refused the token, or the person closed the terminal on it.
  for (final (how, code) in [('was refused', 65), ('was closed', null)]) {
    testWidgets('a terminal that $how hands nothing over', (tester) async {
      final context = await page(tester);
      final backend = _Machine()
        ..theStoreIs = const VaultState(vault: '/vault', exists: true, readable: true, credentials: []);
      final terminals = _Terminals(backend);
      final asked = _Asked(
        prepareOrganizationForge(
          context,
          'git@forge.example.org:acme/access.git',
          localBackend: backend,
          deviceKeys: MemoryDeviceKeyStore(),
          open: terminals.open,
        ),
      );
      await World.settle(tester);
      if (code == null) {
        await tester.tap(find.byKey(const Key('unlock-cancel')));
        await World.settle(tester);
        await tester.tap(find.byKey(const Key('unlock-cancel-yes')));
        await World.settle(tester);
      } else {
        await terminals.end(tester, code);
      }
      expect(
        asked.failure,
        isA<OrganizationRefused>().having((it) => it.words, 'words', contains('nothing was handed over')),
      );
      expect(backend.needs, hasLength(1), reason: 'a failed terminal is not asked about as if it had stored one');
    });
  }

  // Harm: a window that goes away with the terminal open leaves the write going on without a token.
  testWidgets('a window closed on the open terminal hands nothing over', (tester) async {
    final context = await page(tester);
    final backend = _Machine()
      ..theStoreIs = const VaultState(vault: '/vault', exists: true, readable: true, credentials: []);
    final terminals = _Terminals(backend);
    final asked = _Asked(
      prepareOrganizationForge(
        context,
        'git@forge.example.org:acme/access.git',
        localBackend: backend,
        deviceKeys: MemoryDeviceKeyStore(),
        open: terminals.open,
      ),
    );
    await World.settle(tester);
    await tester.pumpWidget(const SizedBox());
    await World.settle(tester);
    expect(asked.failure, isA<OrganizationRefused>());
    expect(terminals.opened.single.closed, isTrue);
    expect(backend.theRecords, isEmpty);
  });

  group("the planner's forge", () {
    // Harm: what the planner names as its forge, coming over its connection, steers the token to another host's
    // vault entry or reaches the vault before it is understood.
    testWidgets('anything but an https origin alone is refused before a vault or a token is touched', (tester) async {
      final context = await page(tester);
      final backend = FakeBackend([]);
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
          prepareForgeForBlock(context, origin, localBackend: backend, deviceKeys: MemoryDeviceKeyStore()),
          throwsA(isA<OrganizationRefused>()),
          reason: origin,
        );
      }
      expect(backend.storeAsked, isEmpty);
    });

    // Harm: the token goes to an instance of another forge than the one asked, or one already kept is overwritten.
    testWidgets("the typed token lands as a credential of the forge's own instance, once", (tester) async {
      final context = await page(tester);
      final backend = _Machine()
        ..theStoreIs = const VaultState(vault: '/vault', exists: true, readable: true, credentials: []);
      final terminals = _Terminals(backend);
      Future<void> prepare(String origin) => prepareForgeForBlock(
        context,
        origin,
        localBackend: backend,
        deviceKeys: MemoryDeviceKeyStore(),
        open: terminals.open,
      );
      final asked = _Asked(prepare('https://github.com'));
      await World.settle(tester);
      await terminals.end(tester, 0);
      expect(asked.ended, isTrue);
      expect(asked.failure, isNull);
      await prepare('https://GitHub.com/');
      expect(terminals.opened.single.command, contains('--instance=github@https://github.com/'));
      expect(terminals.opened.single.command, contains('--id=token-github-com'));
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
      await expectLater(
        prepareForgeForBlock(context, 'https://github.com', localBackend: backend, deviceKeys: MemoryDeviceKeyStore()),
        throwsA(isA<OrganizationRefused>().having((it) => it.words, 'words', contains('GH_TOKEN'))),
      );
      await World.settle(tester);
      expect(find.byType(AlertDialog), findsNothing);
      expect(backend.declared, isEmpty);
    });
  });
}

class _UnansweringBackend extends FakeBackend {
  _UnansweringBackend() : super([]);

  @override
  Future<VaultState> credentials() async => throw const Disconnected('the socket was closed');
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

/// How a hand-on ended, without waiting for it: the test drives its terminal meanwhile.
class _Asked {
  _Asked(Future<void> running) {
    unawaited(running.then((_) => ended = true, onError: (Object error) => failure = error));
  }

  bool ended = false;
  Object? failure;
}

/// The terminals opened, each standing in for `porelo credentials declare` at [machine].
class _Terminals {
  _Terminals([this.machine]);

  final _Machine? machine;
  final opened = <FakeTerminal>[];

  FakeTerminal open(String executable, List<String> arguments, {int columns = 80, int rows = 24, bool echo = true}) {
    final made = FakeTerminal([executable, ...arguments]);
    opened.add(made);
    return made;
  }

  /// Ends the open terminal with [code], its token stored where that is 0, and puts it away.
  Future<void> end(WidgetTester tester, int code) async {
    final command = opened.last.command;
    String option(String name) =>
        command.firstWhere((each) => each.startsWith('--$name=')).substring('--$name='.length);
    if (code == 0) {
      machine!.theRecords = [
        ...machine!.theRecords.where((each) => each.id != option('id')),
        CredentialRecord(
          id: option('id'),
          instance: CredentialInstance(adapter: 'github', address: option('instance').substring('github@'.length)),
          kind: 'token',
          source: 'VAULT',
          protected: true,
          present: true,
        ),
      ];
    }
    opened.last.endsWith(code);
    await World.settle(tester);
    await tester.tap(find.byKey(const Key('unlock-done')));
    await World.settle(tester);
  }
}
