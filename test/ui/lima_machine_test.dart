// Lima runs on a Mac alone, and these run its lines through a POSIX shell.
@TestOn('!windows')
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/porelo_setup.dart';
import 'package:porelo_frontend/src/ui/lima_machine.dart';

import '../features/support/world.dart';
import '../support/lima.dart' show FakeLima;
import '../support/lima_stand_in.dart';

/// The Lima steps on screen, against a `limactl` that does what it is told.
void main() {
  late Directory home;
  late LimaStandIn mac;
  final terminals = <FakeTerminal>[];
  final told = <Machine?>[];
  setUp(() {
    home = Directory.systemTemp.createTempSync('porelo-lima-');
    mac = LimaStandIn(home.path);
    terminals.clear();
    told.clear();
  });
  tearDown(() => home.deleteSync(recursive: true));

  Future<void> show(WidgetTester tester, {bool? snapshots}) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: LimaSteps.standingIn(
              key: UniqueKey(),
              onReady: told.add,
              setupFor: mac.setup,
              snapshots: snapshots,
              openTerminal: (executable, arguments, {int columns = 80, int rows = 24, bool echo = true}) {
                final terminal = FakeTerminal(<String>[executable, ...arguments]);
                terminals.add(terminal);
                return terminal;
              },
            ),
          ),
        ),
      ),
    );
    await World.settle(tester);
  }

  Future<void> tap(WidgetTester tester, String key) async {
    await tester.ensureVisible(find.byKey(Key(key)));
    await World.settle(tester);
    await tester.tap(find.byKey(Key(key)));
    await World.settle(tester);
  }

  Future<void> checkWork(WidgetTester tester) async {
    await tap(tester, 'lima-vm');
    await tester.tap(find.byKey(const Key('lima-vm work')).last);
    await World.settle(tester);
    await tap(tester, 'lima-check');
  }

  String linesIn(WidgetTester tester, String key) => tester
      .widget<SelectableText>(find.descendant(of: find.byKey(Key(key)), matching: find.byType(SelectableText)))
      .data!;

  // Harm: the VM gets other memory than the person left or typed, or a refused number is made all the same.
  testWidgets('half of the memory is proposed, a changed number is the one used, a refused one is not', (tester) async {
    await show(tester);
    expect(tester.widget<TextField>(find.byKey(const Key('lima-memory'))).controller!.text, '16');
    await tester.enterText(find.byKey(const Key('lima-memory')), '64');
    await World.settle(tester);
    expect(find.text('This Mac has 32 GB.'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byKey(const Key('lima-yes'))).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('lima-memory')), '12');
    await World.settle(tester);
    expect(linesIn(tester, 'lima-definition'), contains('memory: 12GiB'));
    await tester.ensureVisible(find.byKey(const Key('lima-yes')));
    await World.settle(tester);
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('lima-yes')));
      while (mac.status['porelo'] != 'Running') {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    await World.settle(tester);
    expect(mac.configs['porelo']!['memory'], '12GiB');
  });

  // Harm: a window from snapshots sets the VM up with a released Porelo that lacks what it expects, or the reverse.
  testWidgets('the packages come from the channel of the window, as shown and as run', (tester) async {
    for (final (snapshots, wanted) in <(bool, String)>[(true, 'snapshots'), (false, 'releases')]) {
      mac = LimaStandIn(home.path)..status['work'] = 'Running';
      await show(tester, snapshots: snapshots);
      await checkWork(tester);
      expect(linesIn(tester, 'lima-lines'), contains('$poreloDebRepository $wanted main'));
      await tap(tester, 'lima-yes');
      expect(mac.ran.join('\n'), contains('$poreloDebRepository $wanted main'));
      terminals.last.endsWith(1);
      await World.settle(tester);
      Navigator.of(tester.element(find.byType(AlertDialog))).pop();
      await World.settle(tester);
    }
  });

  // Harm: the agent a person chose is not installed, or one they did not choose is.
  testWidgets('the agent chosen, and no other, is in the lines shown and run', (tester) async {
    mac.status['work'] = 'Running';
    await show(tester);
    await checkWork(tester);
    expect(linesIn(tester, 'lima-lines'), isNot(contains('porelo-agent')));
    await tap(tester, 'lima-agent porelo-agent-claude');
    const install = 'apt-get install -y porelo porelo-agent-claude';
    expect(linesIn(tester, 'lima-lines'), contains("$install'"));
    await tap(tester, 'lima-yes');
    expect(mac.ran.where((each) => each.contains('apt-get install')).single, endsWith(install));
  });

  // Harm: the person starts the VM before anybody compared it, with a folder in it that the definition does not show.
  testWidgets('only the line that makes the VM is copied, and the box shows what is copied', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map<Object?, Object?>)['text'] as String?;
      return null;
    });
    await show(tester);
    await tester.ensureVisible(find.byKey(const Key('lima-copy')));
    await World.settle(tester);
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('lima-copy')));
      for (var wait = 0; copied == null && wait < 500; wait++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    await World.settle(tester);
    expect(copied, allOf(contains('limactl create'), isNot(contains('limactl start'))));
    expect(linesIn(tester, 'lima-makes'), copied);
    // Another memory is another definition, which the line copied has not.
    await tester.enterText(find.byKey(const Key('lima-memory')), '12');
    await World.settle(tester);
    expect(find.byKey(const Key('lima-copy')), findsOneWidget);
    expect(find.byKey(const Key('lima-yes')), findsOneWidget);
    expect(find.textContaining('Copied.'), findsNothing);
    expect(find.byKey(const Key('lima-again')), findsNothing, reason: 'nothing is compared with a number not copied');
    expect(
      File('${home.path}/Library/Application Support/porelo/lima/porelo.yaml').readAsStringSync(),
      contains('memory: 16GiB'),
      reason: 'the file is still the one the line copied reads',
    );
  });

  // Harm: a person who runs the lines themselves installs packages signed by somebody else, which the window would refuse.
  testWidgets('the lines copied stop at another key too', (tester) async {
    mac.status['work'] = 'Running';
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map<Object?, Object?>)['text'] as String?;
      return null;
    });
    await show(tester);
    await checkWork(tester);
    await tap(tester, 'lima-copy');
    expect(copied, linesIn(tester, 'lima-lines'));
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
  testWidgets('porelo setup runs in a terminal, and the VM is told once its Porelo answers', (tester) async {
    mac.status['work'] = 'Running';
    await show(tester);
    await checkWork(tester);
    await tap(tester, 'lima-yes');
    expect(terminals.single.command, <String>['ssh', 'work', 'porelo', 'setup']);
    expect(told.nonNulls, isEmpty);
    mac.daemon = true;
    terminals.single.endsWith(0);
    await World.settle(tester);
    Navigator.of(tester.element(find.byType(AlertDialog))).pop();
    await World.settle(tester);
    expect(told.last, Machine.lima(name: 'work', vm: 'work', hostKey: FakeLima.key));
  });
}
