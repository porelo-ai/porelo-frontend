@TestOn('linux')
library;

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/src/app/declared_hand_on.dart';
import 'package:porelo_frontend/src/app/forge_tokens.dart';
import 'package:porelo_frontend/src/app/host_session.dart';
import 'package:porelo_frontend/src/app/host_token_sources.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/session.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/token_giving.dart';
import 'package:porelo_frontend/src/app/tunnel.dart';
import 'package:porelo_frontend/src/ui/shell/host_token_dialogs.dart';
import 'package:porelo_host/porelo_host.dart';

import '../features/support/world.dart' show FakeTerminal, World;

const _key = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';

void main() {
  // Harm: the window starts Bash, or another host's config, for a token; or a source is left out and the person asked
  // for another one.
  test('each source is given by porelo-host, with public values only', () async {
    const environment = {'XDG_CONFIG_HOME': '/config'};
    final settings = Settings(MemorySettingsStore());
    final tunnels = Tunnels(settings: settings, configEnvironment: environment);
    final machines = Machines(settings, tunnels: tunnels);
    addTearDown(machines.dispose);
    final card = HostCardSsh(
      name: 'build',
      address: 'build.example.org',
      sshPort: 22,
      hostKey: _key,
      login: 'hana',
      publicKey: _key,
      webPort: 18080,
    );
    final config = card.configPath(environment: environment);
    await machines.add(Machine.fromHostCard(card, socketPath: '/unused', sshConfig: config));
    final giving = TokenGiving((_, {atOnce = false}) async => null);
    addTearDown(giving.dispose);
    final tokens = OrganizationHostTokens(
      machines: machines,
      organization: null,
      hostConnections: null,
      tokens: giving,
      declaredHandOn: DeclaredHandOn((_) async => const HandOn(HandOnOutcome.notDeclared)),
      stepFor: (_) => throw StateError('no step is asked for'),
    );
    for (final (source, secrets, options) in [
      (TokenSource.typed, null, ['--typed', 'GitHub']),
      (
        TokenSource.secretsFile,
        SecretsFile('/home/hana/my secrets.kdbx'),
        ['--keepassxc', '/home/hana/my secrets.kdbx'],
      ),
      (
        TokenSource.secretsFile,
        EnvironmentCentralToken('PORELO_CENTRAL_TOKEN'),
        ['--variable', 'PORELO_CENTRAL_TOKEN'],
      ),
    ]) {
      List<String>? ran;
      final refused = await tokens.giveTokenFrom(
        'build',
        TokenSourceAnswer(source, TokenSourceState.found, '', secrets: secrets),
        forge: 'GitHub',
        stillHere: () => true,
        feed: ({required title, required explanation, required machine, required command, required completed}) async {
          ran = command;
          return (started: true, code: 0, lastLine: '');
        },
      );
      expect(refused, isNull);
      expect(ran, poreloHostCommandLine(['give-token', '--host-name', 'build', '--ssh-config', config, ...options]));
    }
  });

  // Harm: a password pasted before the program turned the echo off stands readable in the terminal.
  test('what is pasted at once into a terminal without echo is never shown', () async {
    for (final echo in [true, false]) {
      final session = Session(
        task: 'token',
        machine: Machine.local(),
        run: const ['/bin/sh', '-c', r'read -r line; echo "read ${#line}"'],
        echo: echo,
      );
      addTearDown(session.dispose);
      session.type('pasted-early\n');
      final over = Completer<void>();
      session.addListener(() {
        if (session.state == SessionState.over && !over.isCompleted) over.complete();
      });
      if (session.state != SessionState.over) await over.future.timeout(const Duration(seconds: 30));
      final shown = session.terminal.buffer.getText();
      expect(shown, contains('read 12'));
      expect(shown.contains('pasted-early'), echo, reason: 'a terminal with echo shows it, which is what is prevented');
    }
  });

  // Harm: the token's own terminal is opened with its echo on, whatever the terminal below could do.
  testWidgets('the terminal a token is fed in opens without echo', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final echoes = <bool>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => feedTokenInATerminal(
              context,
              open: (executable, arguments, {int columns = 80, int rows = 24, bool echo = true}) {
                echoes.add(echo);
                return FakeTerminal([executable, ...arguments]);
              },
            )(title: 'Give', explanation: '', machine: Machine.local(), command: const ['true'], completed: 'Done.'),
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await World.settle(tester);
    expect(echoes, [false]);
    await tester.pumpWidget(const SizedBox());
    await World.settle(tester);
  });
}
