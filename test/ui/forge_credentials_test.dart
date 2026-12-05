import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/host_session.dart';
import 'package:porelo_frontend/src/app/forge.dart';
import 'package:porelo_frontend/src/app/forge_connection.dart';
import 'package:porelo_frontend/src/app/machine_clearing.dart';
import 'package:porelo_frontend/src/ui/forges_view.dart';

import '../features/support/world.dart';

const repository = ForgeRepository(
  fullName: 'acme/api',
  sshUrl: 'git@github.com:acme/api.git',
  httpsUrl: 'https://github.com/acme/api.git',
  defaultBranch: 'main',
  admin: false,
  push: true,
  private: true,
);

Future<void> _connectToAddress(WidgetTester tester, String address) async {
  final field = find.byKey(const Key('forge-address'));
  await tester.enterText(field, address);
  expect(
    tester.widget<TextField>(field).controller!.text,
    address,
    reason: 'the validation case must reach the form without input normalization',
  );
  final connect = find.byKey(const Key('forge-connect'));
  await tester.ensureVisible(connect);
  await tester.tap(connect);
  await World.settle(tester);
}

void main() {
  // Harm: a token in a form can enter widget state, captures and diagnostics.
  testWidgets('connecting and changing a forge offer no token field', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final forges = ForgeConnection(MemoryForgeTokens());
    addTearDown(forges.dispose);
    for (final editing in <ForgeEntry?>[
      null,
      const ForgeEntry(id: 'github.com', kind: 'github', name: 'GitHub', address: 'github.com'),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ForgeForm(forges: forges, editing: editing, onDone: (_) {}),
          ),
        ),
      );
      final fields = tester.widgetList<TextField>(find.byType(TextField)).toList();
      expect(fields, hasLength(editing == null ? 2 : 1), reason: 'only the public name and address belong in the form');
      expect(
        fields.any((each) => each.obscureText),
        isFalse,
        reason: 'a secret must be entered only at the terminal prompt',
      );
    }
  });

  for (final address in [
    'https://github.com',
    'github.com/path',
    'github.com;id',
    '-github.com',
    // A line break cannot reach this single-line field; forgeAddress refuses it (porelo_host's forge_key_test).
    'user@github.com',
    'github.com:443',
    r'$(id).com',
  ]) {
    // Harm: a forge address must not select another command or credential entry.
    testWidgets('invalid forge address ${address.codeUnits} opens no terminal', (tester) async {
      final commands = <List<String>>[];
      final terminals = <FakeTerminal>[];
      final forges = ForgeConnection(
        MemoryForgeTokens(),
        openTerminal: (executable, arguments, {int columns = 80, int rows = 24}) {
          commands.add([executable, ...arguments]);
          final terminal = FakeTerminal([]);
          terminals.add(terminal);
          return terminal;
        },
      );
      addTearDown(forges.dispose);
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ForgeForm(useToken: true, forges: forges, onDone: (_) {}),
          ),
        ),
      );
      await _connectToAddress(tester, 'Git.Example.org');
      final validCommand = <String>[poreloHost(), 'key', 'set', 'git.example.org'];
      expect(commands, <List<String>>[validCommand], reason: 'the positive control must reach the injected terminal');
      expect(find.byKey(const Key('unlock-terminal')), findsOneWidget);
      expect(find.byKey(const Key('forge-form-problem')), findsNothing);
      // An unsuccessful exit returns to the form without reading or saving a token.
      terminals.single.endsWith(1);
      await World.settle(tester);
      await tester.tap(find.byKey(const Key('unlock-done')));
      await World.settle(tester);
      expect(find.byKey(const Key('unlock-terminal')), findsNothing);

      await _connectToAddress(tester, address);
      expect(commands, <List<String>>[validCommand], reason: 'the invalid address must start no additional process');
      expect(terminals, hasLength(1), reason: 'only the valid positive control may open a terminal');
      expect(find.byKey(const Key('unlock-terminal')), findsNothing);
      expect(find.byKey(const Key('forge-form-problem')), findsOneWidget);
    });
  }

  // Harm: a UI must not pipe a token to a process or use a shell to interpret its address.
  testWidgets('connecting opens the local helper with one host argument and waits for the store', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final commands = <List<String>>[];
    final terminal = FakeTerminal([]);
    final tokens = MemoryForgeTokens();
    final forge = FakeForge();
    final forges = ForgeConnection(
      tokens,
      forgeFor: (_, _) => forge,
      openTerminal: (executable, arguments, {int columns = 80, int rows = 24}) {
        commands.add([executable, ...arguments]);
        return terminal;
      },
    );
    addTearDown(forges.dispose);
    var saved = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ForgeForm(useToken: true, forges: forges, onDone: (_) => saved = true),
        ),
      ),
    );
    await _connectToAddress(tester, 'Git.Example.org');
    expect(commands.single, [poreloHost(), 'key', 'set', 'git.example.org']);
    expect(terminal.typed, isEmpty, reason: 'the interface sends no secret to the prompt');
    expect(saved, isFalse);
    terminal.endsWith(0);
    await World.settle(tester);
    await tester.tap(find.byKey(const Key('unlock-done')));
    await World.settle(tester);
    expect(saved, isFalse, reason: 'exit zero cannot replace checking the stored entry');
    expect(forges.entries, isEmpty);
  });

  group('the forge\'s sign-in first', () {
    Future<List<List<String>>> connect(
      WidgetTester tester, {
      String address = 'git.example.org',
      String? clientId,
      String? thenAddress,
      bool byToken = false,
    }) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final commands = <List<String>>[];
      final forges = ForgeConnection(
        MemoryForgeTokens(),
        forgeFor: (_, _) => FakeForge(),
        openTerminal: (executable, arguments, {int columns = 80, int rows = 24}) {
          commands.add([executable, ...arguments]);
          return FakeTerminal([]);
        },
      );
      addTearDown(forges.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ForgeForm(useToken: true, forges: forges, onDone: (_) {}),
          ),
        ),
      );
      await tester.enterText(find.byKey(const Key('forge-address')), address);
      await World.settle(tester);
      if (clientId != null) await tester.enterText(find.byKey(const Key('forge-client-id')), clientId);
      await World.settle(tester);
      if (thenAddress != null) {
        await tester.enterText(find.byKey(const Key('forge-address')), thenAddress);
        await World.settle(tester);
      }
      final button = find.byKey(Key(byToken ? 'forge-enter-token' : 'forge-connect'));
      await tester.ensureVisible(button);
      await tester.tap(button);
      await World.settle(tester);
      return commands;
    }

    // Harm: the person types a token where the forge's own sign-in could have kept one.
    testWidgets('an instance with its app\'s client id is signed in to by the forge', (tester) async {
      expect(await connect(tester, clientId: 'Iv1.theirs'), [
        [poreloHost(), 'key', 'sign-in', 'git.example.org', '--client-id', 'Iv1.theirs'],
      ]);
    });

    // Harm: a person whose forge offers no sign-in, or who wants a token, is left without a way to connect.
    testWidgets('a token can still be entered instead', (tester) async {
      expect(await connect(tester, clientId: 'Iv1.theirs', byToken: true), [
        [poreloHost(), 'key', 'set', 'git.example.org'],
      ]);
    });

    // Harm: github.com is connected by a typed token although Porelo's own app signs in there.
    testWidgets('github.com is signed in to with Porelo\'s app', (tester) async {
      expect(await connect(tester, address: 'github.com'), [
        [poreloHost(), 'key', 'sign-in', 'github.com'],
      ]);
    });

    // Harm: a client id typed for another instance, hidden once the address is github.com again, signs in to
    // github.com with an app the person no longer sees.
    testWidgets('a client id typed for another instance is not used once the address is github.com', (tester) async {
      expect(await connect(tester, clientId: 'Iv1.theirs', thenAddress: 'github.com'), [
        [poreloHost(), 'key', 'sign-in', 'github.com'],
      ]);
    });

    // Harm: an instance without an app is sent to a sign-in that cannot work.
    testWidgets('an instance without a client id asks for a token', (tester) async {
      expect(await connect(tester), [
        [poreloHost(), 'key', 'set', 'git.example.org'],
      ]);
      expect(find.byKey(const Key('forge-enter-token')), findsNothing);
    });
  });

  // Harm: clearing must not revoke forge access outside the machine being cleared.
  test('clearing leaves legacy deploy keys at the forge', () async {
    final backend = FakeBackend([]);
    await backend.open();
    backend.theStoreIs = const VaultState(
      vault: '',
      exists: true,
      readable: true,
      credentials: [Credential(name: 'git.token.github.com', type: 'api-key', characters: 12)],
    );
    final old = await backend.deployKey('api', upstream: repository.sshUrl);
    final forge = FakeForge();
    await forge.addDeployKey('acme/api', title: old.title, key: old.publicKey, readOnly: true);
    forge.keyCalls.clear();
    final tokens = MemoryForgeTokens();
    await tokens.write('github.com', 'ghp_accepted');
    final forges = ForgeConnection(
      tokens,
      forgeFor: (token, _) {
        forge.tokensTried.add(token);
        return forge;
      },
      workspaceFor: (_, _) => FakeWorkspace(),
    );
    addTearDown(forges.dispose);
    await forges.load();
    final clearing = MachineClearing(backend, forges, machineName: 'vm');
    addTearDown(clearing.dispose);
    await clearing.look();
    await clearing.clearIt();
    expect(clearing.problem, isNull);
    expect(clearing.cleared?.refused, isFalse);
    expect(forge.keyCalls, isEmpty, reason: 'clearing must not even list or check deploy keys');
    expect(backend.deployKeysMade, hasLength(1), reason: 'the preexisting legacy key is the entire reference set');
    expect(
      forge.keysOf['acme/api'],
      hasLength(1),
      reason: 'only the daemon reports legacy keys; the interface never removes them',
    );
  });
}
