import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/attention.dart';
import 'package:porelo_frontend/src/app/host_access.dart';
import 'package:porelo_frontend/src/app/host_progress.dart';
import 'package:porelo_frontend/src/app/host_runs.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/pty.dart' show TerminalStillRunning, closeBound;
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/ui/attention_view.dart';
import 'package:porelo_frontend/src/ui/host_dialog.dart';
import 'package:porelo_frontend/src/ui/shell/server_identity.dart';
import 'package:porelo_host/porelo_host.dart' as host show Step, StepState;
import 'package:porelo_host/porelo_host.dart' show BroughtIdentity, PreparedHost;
import 'package:xterm/xterm.dart';

import '../features/support/world.dart' show FakeBackend, FakeTerminal, World;
import '../support/host_organization.dart';
import '../support/host_process.dart';
import '../support/kept_host.dart';
import '../support/signed_host.dart';

const _file = '/home/a/keys.kdbx';

void main() {
  late Settings settings;
  late HostFixture fixture;
  late HostAccess access;
  late HostRuns runs;
  late ServerIdentity identity;
  late Machines machinesNow;
  late BuildContext inside;
  late List<FakeTerminal> terminals;
  late int picks;
  late String? picked;
  late Future<void>? choosing;

  Future<void> pump(WidgetTester tester, {String? cardKey = hostKey}) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    terminals = [];
    picks = 0;
    picked = _file;
    choosing = null;
    settings = Settings(MemorySettingsStore());
    final machines = machinesNow = Machines(settings, reach: (_) => FakeBackend(const []), tunnels: RecordingTunnels());
    fixture = HostFixture()..cardHostKey = cardKey;
    access = await fixture.access(settings);
    runs = HostRuns(machines, hostAccess: access, environment: {'XDG_STATE_HOME': Directory.systemTemp.path});
    await settings.rememberHostUp(
      'orchard',
      signedSetup.withPreparedHost(PreparedHost.read(sshCompletion())).withIdentity(const SetupIdentity(offered: true)),
    );
    final attention = Attention(machines, settings)..hostRuns = runs;
    // A test may pump more than once: each round puts away its own.
    final (runsHere, settingsHere) = (runs, settings);
    addTearDown(() {
      attention.dispose();
      runsHere.dispose();
      machines.dispose();
      settingsHere.dispose();
    });
    identity = ServerIdentity(
      context: () => inside,
      machines: machines,
      runs: () => runs,
      settings: settings,
      pick: ({initialDirectory, title}) async {
        picks++;
        await choosing;
        return picked;
      },
      open: (executable, arguments, {int columns = 80, int rows = 24, bool echo = true}) {
        final terminal = _Terminal([executable, ...arguments]);
        terminals.add(terminal);
        return terminal;
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              inside = context;
              return ListenableBuilder(
                listenable: runs,
                builder: (context, _) => Column(
                  children: [
                    ...identity.offer('orchard'),
                    Expanded(
                      child: AttentionView(
                        attention: attention,
                        onDecide: (_, _, {required allow}) {},
                        onReview: (_) {},
                        actionsFor: (_) => [],
                        onKeepIdentity: (host) => unawaited(identity.keep(host)),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
    await World.settle(tester);
  }

  /// All that the open terminal still holds, scrolled back or not.
  String held(WidgetTester tester) {
    final terminal = tester.widget<TerminalView>(find.byType(TerminalView)).terminal;
    return [
      for (final buffer in [terminal.mainBuffer, terminal.altBuffer])
        for (var row = 0; row < buffer.lines.length; row++) buffer.lines[row].getText(),
    ].join('\n').trim();
  }

  Future<void> press(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await World.settle(tester);
  }

  Future<void> closeIt(WidgetTester tester) async {
    Navigator.of(tester.element(find.byType(TerminalView))).pop();
    await World.settle(tester);
  }

  // Harm: from a computer without a vault the identity is kept nowhere, and a lost server cannot come back.
  testWidgets('the offer keeps the identity in KeePassXC, checked by the card, and is then gone', (tester) async {
    await pump(tester);
    expect(find.text('Keep the identity of orchard'), findsOneWidget);
    await press(tester, find.text('Keep it in KeePassXC…'));
    expect(picks, 1);
    final command = terminals.single.command;
    expect(command, containsAllInOrder(['keep-identity', '--host-name', 'orchard']));
    expect(command, containsAllInOrder(['--card-key', hostKey]));
    expect(command, containsAllInOrder(['--keepassxc', _file]));
    // Harm: a person waits for a program that waits for them.
    expect(find.text('Waiting for the password.'), findsOneWidget);
    // Harm: a person is told KeePassXC asks, and types its password into a program they were not told of.
    expect(find.textContaining('Porelo asks for the password of $_file in the terminal'), findsOneWidget);
    terminals.single.endsWith(0);
    await World.settle(tester);
    await closeIt(tester);
    expect(runs.identityFile('orchard'), _file);
    expect(find.text('Keep the identity of orchard'), findsNothing);
  });

  // Harm: a KeePassXC that refused is taken for kept.
  testWidgets('a keeping that was refused keeps the offer', (tester) async {
    await pump(tester);
    await press(tester, find.text('Keep it in KeePassXC…'));
    terminals.single
      ..prints('The entry names another key.\r\n')
      ..endsWith(65);
    await World.settle(tester);
    await closeIt(tester);
    expect(runs.identityFile('orchard'), isEmpty);
    expect(find.text('Keep the identity of orchard'), findsOneWidget);
  });

  testWidgets('Not now puts the offer away for good', (tester) async {
    await pump(tester);
    await press(tester, find.text('Not now'));
    expect(find.text('Keep the identity of orchard'), findsNothing);
    expect(terminals, isEmpty);
  });

  // Harm: the code stays readable in the window's memory after the person wrote it down, or can be pasted elsewhere.
  testWidgets('the code goes from the terminal once its program ended', (tester) async {
    await pump(tester);
    await press(tester, find.text('Show the recovery code…'));
    expect(terminals.single.command, containsAllInOrder(['show-code', '--host-name', 'orchard']));
    terminals.single.prints('orchard, 2026-12-26\r\n\r\n 1  EXAMP     8  Y6E0T\r\n${'more\r\n' * 60}Press Enter. ');
    await World.settle(tester);
    expect(held(tester), contains('EXAMP'));
    terminals.single.endsWith(0);
    await World.settle(tester);
    expect(held(tester), isEmpty);
    expect(find.textContaining('EXAMP'), findsNothing);
    await closeIt(tester);
    expect(runs.offersIdentity('orchard'), isFalse);
  });

  testWidgets('the code goes too where the terminal is closed before its program ended', (tester) async {
    await pump(tester);
    await press(tester, find.text('Show the recovery code…'));
    terminals.single.prints(' 1  EXAMP     8  Y6E0T\r\n');
    await World.settle(tester);
    final terminal = tester.widget<TerminalView>(find.byType(TerminalView)).terminal;
    await press(tester, find.text('Close'));
    expect(find.byType(TerminalView), findsNothing, reason: 'it asks nothing');
    expect(terminals.single.closed, isTrue);
    expect(
      [for (var row = 0; row < terminal.buffer.lines.length; row++) terminal.buffer.lines[row].getText()].join(),
      isNot(contains('EXAMP')),
    );
    expect(runs.offersIdentity('orchard'), isTrue, reason: 'it was not written down');
  });

  group('bringing an identity back', () {
    Future<Future<SetupIdentity?>> bring(WidgetTester tester, {String file = _file}) async {
      await pump(tester);
      final brought = identity.bring(
        hostName: 'orchard',
        address: '192.0.2.7',
        hostKey: 'ssh-ed25519 NEW',
        cardKey: hostKey,
        publicKey: 'ssh-ed25519 MINE',
        file: file,
      );
      await World.settle(tester);
      return brought;
    }

    testWidgets('answers its digest where it answers with the key of the card', (tester) async {
      final brought = await bring(tester);
      expect(find.text('Waiting for the password.'), findsOneWidget);
      expect(
        terminals.single.command,
        containsAllInOrder([
          '--host-key',
          'ssh-ed25519 NEW',
          '--card-key',
          hostKey,
          '--public-key',
          'ssh-ed25519 MINE',
        ]),
      );
      terminals.single
        ..prints('${BroughtIdentity(sha256: 'ab' * 32, sshHostKey: hostKey).line}\r\n')
        ..endsWith(0);
      await World.settle(tester);
      // By itself: until it is closed only this window knows what lies on the server.
      expect(find.byType(TerminalView), findsNothing);
      final kept = (await brought)!;
      expect(kept.brought!.sha256, 'ab' * 32);
      expect(kept.file, _file);
    });

    // Harm: another server's identity is set up under this name.
    testWidgets('answers none for another key, words that are no answer, or an end that is no success', (tester) async {
      const other = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgI';
      for (final (said, code) in [
        (BroughtIdentity(sha256: 'ab' * 32, sshHostKey: other).line, 0),
        ('done', 0),
        (BroughtIdentity(sha256: 'ab' * 32, sshHostKey: hostKey).line, 65),
      ]) {
        final brought = await bring(tester);
        terminals.single
          ..prints('$said\r\n')
          ..endsWith(code);
        await World.settle(tester);
        if (code != 0) await closeIt(tester);
        expect(await brought, isNull, reason: '$said $code');
      }
    });

    // Harm: the terminal's program does not end when it is closed, and the code stays in the window's memory.
    testWidgets('what the terminal held goes also where closing it failed', (tester) async {
      final brought = await bring(tester, file: '');
      terminals.single.prints('Group  1 of 13: EXAMP\r\n');
      await World.settle(tester);
      expect(held(tester), contains('EXAMP'));
      final terminal = tester.widget<TerminalView>(find.byType(TerminalView)).terminal;
      (terminals.single as _Terminal).outlives = true;
      await closeIt(tester);
      expect(await brought, isNull);
      expect(
        [for (var row = 0; row < terminal.buffer.lines.length; row++) terminal.buffer.lines[row].getText()]
            .join()
            .trim(),
        isEmpty,
      );
    });

    testWidgets('by the code names no file', (tester) async {
      final brought = await bring(tester, file: '');
      expect(terminals.single.command.last, '--code');
      terminals.single.endsWith(130);
      await World.settle(tester);
      await closeIt(tester);
      expect(await brought, isNull);
    });
  });

  // Harm: the kept entry lacks the read keys added since, and it is found out on the day the server is lost.
  testWidgets('an older entry is a row of Needs you until it is kept again, in the same file', (tester) async {
    await pump(tester);
    await runs.identityAnswered('orchard', file: _file);
    await runs.identityGrew('orchard');
    await World.settle(tester);
    expect(find.text('orchard: its kept identity is older than the server'), findsOneWidget);
    expect(
      find.text('Repositories were added since. The entry in KeePassXC still brings the server back.'),
      findsOneWidget,
    );
    await press(tester, find.text('Keep it again…'));
    expect(picks, 0, reason: 'the file is known');
    expect(terminals.single.command.last, _file);
    terminals.single.endsWith(0);
    await World.settle(tester);
    await closeIt(tester);
    expect(find.text('orchard: its kept identity is older than the server'), findsNothing);
  });

  // Harm: the server's keys are read and written down though nobody can say whose server answered.
  testWidgets('without a key on the card nothing is offered and nothing runs', (tester) async {
    await pump(tester, cardKey: null);
    expect(find.text('Keep the identity of orchard'), findsNothing);
    expect(identity.whyNot('orchard'), contains('names no SSH host key'));
    await identity.showCode('orchard');
    expect((await identity.keep('orchard'))!.state, IdentityKeepingState.refused);
    expect(terminals, isEmpty);
  });

  // Harm: a person who closes the file chooser takes Porelo off without a word that the server's keys go with it.
  testWidgets('with no file chosen before a take-down the loss is said, and it can be kept or taken off', (
    tester,
  ) async {
    await pump(tester);
    picked = null;
    final commands = <String>[];
    openHostTakeDownDialog(
      inside,
      project: 'orchard',
      machines: machinesNow,
      settings: settings,
      hostRuns: runs,
      keepIdentity: identity.keep,
      identityPlace: 'your KeePassXC file',
      readHostProgress: (_) async => const HostProgress(),
      start: (_, arguments) async {
        commands.add(arguments.join(' '));
        return HostProcess()
          ..line(host.Step('org-status', host.StepState.done, words: jsonEncode({'persons': <Object>[]})))
          ..end(0);
      },
    ).ignore();
    await World.settle(tester);
    expect(terminals, isEmpty);
    expect(
      find.text(
        'The identity of orchard is not kept in your KeePassXC file: no file was chosen. Once Porelo is off, its keys '
        'are gone from the server. If you wrote down its recovery code, a new server can still be set up as orchard '
        'with it; the keys for its repositories are then made anew, with your forge token. Without it, a new server '
        'gets a new key and a new card.',
      ),
      findsOneWidget,
    );
    final off = find.byKey(const Key('host-confirm-down'));
    // Harm: the filled button under the words of the loss is the one that makes it real.
    expect(tester.widget<OutlinedButton>(off).onPressed, isNotNull);
    final keep = find.byKey(const Key('host-keep-identity-again'));
    expect(tester.widget<FilledButton>(keep).onPressed, isNotNull);
    expect(
      find.descendant(of: keep, matching: find.text('Keep it in KeePassXC…')),
      findsOneWidget,
      reason: 'it was never kept',
    );
    final asked = commands.length;
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await World.settle(tester);
    expect(picks, 2, reason: 'Enter asks for the file again');
    expect(commands, hasLength(asked), reason: 'and takes nothing down');
    picked = _file;
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await World.settle(tester);
    terminals.single.endsWith(65);
    await World.settle(tester);
    await closeIt(tester);
    expect(tester.widget<FilledButton>(off).onPressed, isNull, reason: 'a refusal still blocks');
    picked = null;
    await press(tester, find.byKey(const Key('host-keep-identity-again')));
    await press(tester, off);
    // Reading who holds an account runs first and again at the end; the one other run takes it off.
    expect(commands.where((each) => each != commands.first), hasLength(1), reason: 'a tap takes it off');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  // Harm: closing the chooser of the offer is answered with a warning, or a window that went is taken for a choice.
  testWidgets('no file chosen says nothing at the offer, and a window gone meanwhile is no choice', (tester) async {
    await pump(tester);
    picked = null;
    await press(tester, find.text('Keep it in KeePassXC…'));
    expect(picks, 1);
    expect(find.text('Keep the identity of orchard'), findsOneWidget);
    expect(find.textContaining('no file was chosen'), findsNothing);
    final chosen = Completer<void>();
    choosing = chosen.future;
    final keeping = identity.keep('orchard');
    await tester.pumpWidget(const SizedBox.shrink());
    chosen.complete();
    expect(await keeping, isNull);
  });

  // Harm: with the file known the terminal never opens and Porelo can never be taken off, or a refusal sends the
  // person to a vault this computer does not have.
  testWidgets('before a take-down it goes to the known KeePassXC file, and a refusal names that place', (tester) async {
    await pump(tester);
    await runs.identityAnswered('orchard', file: _file);
    openHostTakeDownDialog(
      inside,
      project: 'orchard',
      machines: machinesNow,
      settings: settings,
      hostRuns: runs,
      keepIdentity: identity.keep,
      identityPlace: 'your KeePassXC file',
      start: (_, _) async => HostProcess()..end(1),
    ).ignore();
    await World.settle(tester);
    expect(tester.takeException(), isNull);
    expect(terminals.single.command, containsAllInOrder(['keep-identity', '--keepassxc', _file]));
    expect(find.textContaining('Keeping the identity of orchard in your KeePassXC file'), findsOneWidget);
    terminals.single.endsWith(65);
    await World.settle(tester);
    await closeIt(tester);
    expect(find.textContaining('The identity of orchard is not kept in your KeePassXC file:'), findsOneWidget);
    expect(find.textContaining('Porelo-Vault'), findsNothing);
    expect(find.textContaining("only once the identity is kept: the server's keys go with Porelo"), findsOneWidget);
    expect(find.text('Keep it again…'), findsOneWidget, reason: 'an older entry is kept there');
    final again = find.byKey(const Key('host-keep-identity-again'));
    expect(tester.widget<TextButton>(again).onPressed, isNotNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

/// A terminal whose program may not end in time when it is closed.
class _Terminal extends FakeTerminal {
  _Terminal(super.command);

  bool outlives = false;

  @override
  Future<void> close() async {
    await super.close();
    if (outlives) throw TerminalStillRunning(ended, closeBound);
  }
}
