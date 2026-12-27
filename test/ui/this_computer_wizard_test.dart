// Lima runs on a Mac alone, and these run its lines through a POSIX shell.
@TestOn('!windows')
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/porelo_setup.dart';
import 'package:porelo_frontend/src/ui/this_computer_wizard.dart';

import '../features/support/world.dart';
import '../support/lima.dart' show FakeLima;
import '../support/lima_stand_in.dart';

/// The wizard that sets this computer up in a Lima VM, against a `limactl` that does what it is told.
void main() {
  late Directory home;
  late LimaStandIn mac;
  final terminals = <FakeTerminal>[];
  final answered = <Machine?>[];
  setUp(() {
    home = Directory.systemTemp.createTempSync('porelo-lima-');
    mac = LimaStandIn(home.path);
    terminals.clear();
    answered.clear();
  });
  tearDown(() => home.deleteSync(recursive: true));

  Future<void> show(WidgetTester tester, {bool? snapshots, String? vm, List<String> taken = const []}) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            key: const Key('open'),
            onPressed: () async => answered.add(
              await showDialog<Machine>(
                context: context,
                builder: (_) => LimaWizard(
                  setupFor: mac.setup,
                  vm: vm,
                  taken: taken,
                  snapshots: snapshots,
                  openTerminal: (executable, arguments, {int columns = 80, int rows = 24, bool echo = true}) {
                    final terminal = FakeTerminal(<String>[executable, ...arguments]);
                    terminals.add(terminal);
                    return terminal;
                  },
                ),
              ),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('open')));
    await World.settle(tester);
  }

  Future<void> tap(WidgetTester tester, String key) async {
    await tester.ensureVisible(find.byKey(Key(key)));
    await World.settle(tester);
    await tester.tap(find.byKey(Key(key)));
    await World.settle(tester);
  }

  /// Waits until the setup says why it stopped: it reads Lima's files, which the fake clock does not move.
  Future<void> untilStopped(WidgetTester tester) async {
    for (var turn = 0; turn < 50 && find.byKey(const Key('setup-stopped')).evaluate().isEmpty; turn++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await World.settle(tester);
    }
  }

  String linesOf(WidgetTester tester, String key) => tester.widget<SelectableText>(find.byKey(Key(key))).data!;

  String linesOfLeaving(WidgetTester tester) => tester.widget<Text>(find.byKey(const Key('setup-stays'))).data!;

  String linesIn(WidgetTester tester, String key) => tester
      .widget<SelectableText>(find.descendant(of: find.byKey(Key(key)), matching: find.byType(SelectableText)))
      .data!;

  /// The lines of the setup, opened to be read.
  Future<String> lines(WidgetTester tester) async {
    if (find.byKey(const Key('setup-lines')).evaluate().isEmpty) await tap(tester, 'setup-show-lines');
    return linesIn(tester, 'setup-lines');
  }

  bool offered(WidgetTester tester, String key) => tester.widget<FilledButton>(find.byKey(Key(key))).onPressed != null;

  String step(WidgetTester tester) => tester.widget<Text>(find.byKey(const Key('setup-at'))).data!;

  // Harm: the VM gets other memory than the person left or typed, or a refused number is made all the same.
  testWidgets('half of the memory is proposed, a changed number is the one used, a refused one is not', (tester) async {
    await show(tester);
    expect(tester.widget<TextField>(find.byKey(const Key('lima-memory'))).controller!.text, '16');
    await tester.enterText(find.byKey(const Key('lima-memory')), '64');
    await World.settle(tester);
    expect(find.text('This Mac has 32 GB.'), findsOneWidget);
    expect(offered(tester, 'setup-make'), isFalse);
    await tester.enterText(find.byKey(const Key('lima-memory')), '12');
    await World.settle(tester);
    await tap(tester, 'lima-show-definition');
    expect(linesIn(tester, 'lima-definition'), contains('memory: 12GiB'));
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('setup-make')));
      while (mac.status['porelo'] != 'Running') {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    await World.settle(tester);
    expect(mac.configs['porelo']!['memory'], '12GiB');
    expect(step(tester), 'Step 3 of 5 — The agents', reason: 'it goes on by itself');
    // Harm: a person who leaves takes the VM for gone, or makes a second one the next time.
    await tap(tester, 'wizard-leave');
    expect(linesOfLeaving(tester), contains('The VM porelo stays in Lima.'));
    await tap(tester, 'wizard-confirm leave');
    expect(answered, [null]);
    await show(tester);
    expect(step(tester), 'Step 3 of 5 — The agents');
  });

  // Harm: the name proposed is refused, since a machine on the list has it, or typing adds to it.
  testWidgets('the name proposed is the next one free, and typing replaces it', (tester) async {
    await show(tester, taken: ['Porelo', 'Porelo 2']);
    final name = tester.widget<TextField>(find.byKey(const Key('machine-name')));
    expect(name.controller!.text, 'Porelo 3');
    expect(name.controller!.selection.textInside(name.controller!.text), name.controller!.text);
    expect(name.autofocus, isTrue);
  });

  // Harm: a VM with a folder of the Mac in it that nobody was shown is set up all the same, by Check again or by Back.
  testWidgets('a VM that is not the one shown is never gone on with', (tester) async {
    mac.added = <String, Object?>{
      'mounts': <Object?>[
        <String, Object?>{'location': '~/work'},
      ],
    };
    await show(tester);
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('setup-make')));
      while (mac.configs['porelo'] == null) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    await untilStopped(tester);
    expect(linesOf(tester, 'setup-stopped'), contains('the folder ~/work'));
    await tap(tester, 'setup-check-again');
    await untilStopped(tester);
    expect(step(tester), startsWith('Step 2 of 5'));
    expect(linesOf(tester, 'setup-stopped'), contains('the folder ~/work'));
    await tap(tester, 'wizard-back');
    expect(find.byKey(const Key('setup-vm porelo')), findsNothing);
    await tap(tester, 'lima-show-definition');
    for (var turn = 0; turn < 50 && !linesIn(tester, 'lima-makes').contains('--name=porelo-2'); turn++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await World.settle(tester);
      expect(find.byKey(const Key('setup-vm porelo')), findsNothing, reason: 'not even while Lima is asked');
    }
    expect(linesIn(tester, 'lima-makes'), contains('--name=porelo-2'));
  });

  // Harm: a window from snapshots sets the VM up with a released Porelo that lacks what it expects, or the reverse.
  testWidgets('the packages come from the channel of the window, as shown and as run', (tester) async {
    for (final (snapshots, wanted) in <(bool, String)>[(true, 'snapshots'), (false, 'releases')]) {
      mac = LimaStandIn(home.path)..status['work'] = 'Running';
      await show(tester, snapshots: snapshots, vm: 'work');
      await tap(tester, 'setup-agent porelo-agent-claude');
      expect(await lines(tester), contains('$poreloDebRepository $wanted main'));
      await tap(tester, 'setup-install');
      expect(mac.ran.join('\n'), contains('$poreloDebRepository $wanted main'));
      await tester.pumpWidget(const SizedBox.shrink());
      await World.settle(tester);
    }
  });

  // Harm: the agent a person chose is not installed, one they did not choose is, or a Porelo without any is set up.
  testWidgets('the agent chosen, and no other, is in the lines shown and run', (tester) async {
    mac.status['work'] = 'Running';
    await show(tester, vm: 'work');
    expect(offered(tester, 'setup-install'), isFalse);
    expect(find.text('Choose at least one agent.'), findsOneWidget);
    expect(await lines(tester), isNot(contains('porelo-agent')));
    await tap(tester, 'setup-agent porelo-agent-claude');
    const install = 'apt-get install -y porelo porelo-agent-claude';
    expect(await lines(tester), contains("$install'"));
    await tap(tester, 'setup-install');
    expect(mac.ran.where((each) => each.contains('apt-get install')).single, endsWith(install));
  });

  // Harm: a person who runs the lines themselves installs packages signed by somebody else, which the window would refuse.
  testWidgets('the lines copied stop at another key too', (tester) async {
    mac.status['work'] = 'Running';
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map<Object?, Object?>)['text'] as String?;
      return null;
    });
    await show(tester, vm: 'work');
    await tap(tester, 'setup-agent porelo-agent-claude');
    await tap(tester, 'setup-copy');
    expect(copied, await lines(tester));
    final log = File('${home.path}/log');
    // Only the check runs; every other line is noted and does nothing.
    mac
      ..program('sudo', 'case "\$*" in *came=*) exec "\$@";; *) echo "\$*" >> "${log.path}";; esac')
      ..program('porelo', 'echo "porelo \$*" >> "${log.path}"');
    for (final (fingerprint, lines) in <(String, int)>[
      (poreloKeyFingerprint, 6),
      ('0000111122223333444455556666777788889999', 1),
    ]) {
      if (log.existsSync()) log.deleteSync();
      mac.program('gpg', "cat <<'KEY'\n${keyOf(<String>[fingerprint])}KEY");
      Process.runSync('/bin/sh', <String>['-c', copied!], environment: mac.path);
      expect(log.readAsLinesSync(), hasLength(lines));
    }
  });

  // Harm: the passphrase is asked where nobody can type it, or the VM is watched before its Porelo answers.
  testWidgets('porelo setup runs in a terminal, and the VM is given once its Porelo answers', (tester) async {
    mac.status['work'] = 'Running';
    await show(tester, vm: 'work');
    await tap(tester, 'setup-agent porelo-agent-claude');
    await tap(tester, 'setup-install');
    expect(terminals.single.command, <String>['ssh', 'work', 'porelo', 'setup']);
    mac.daemon = true;
    terminals.single.endsWith(0);
    await World.settle(tester);
    await tap(tester, 'unlock-done');
    expect(step(tester), 'Step 5 of 5 — Done');
    expect(find.byKey(const Key('wizard-leave')), findsNothing);
    expect(answered, isEmpty);
    await tap(tester, 'setup-open');
    expect(answered.single, Machine.lima(name: 'Porelo', vm: 'work', hostKey: FakeLima.key));
  });
}
