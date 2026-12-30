import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_block/testing.dart';
import 'package:porelo_frontend/src/app/desk.dart';

import '../features/support/world.dart';

void main() {
  late FakeBlock block;
  late BlockHost host;

  Future<void> start(WidgetTester tester) async {
    await World.startBackend(World.work);
    World.makeBlocks = (hostOf) {
      host = hostOf('one');
      return [block = FakeBlock(id: 'one', name: 'One')];
    };
    await World.startApp(tester);
    tester.view
      ..physicalSize = const Size(1280, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await World.settle(tester);
  }

  // Harm: a service a block did not reach at the start stays unreached until the window is restarted.
  testWidgets('refreshing by hand has a block look again', (tester) async {
    await start(tester);
    expect(block.refreshed, 0);
    await World.tapInView(tester, 'refresh-all');
    await World.settle(tester);
    expect(block.refreshed, 1);
  });

  // Harm: a line a block has typed is run on the person's behalf, or goes into a shell that is not ready and is lost.
  // Not on Windows: this computer is a WSL distribution there, which this fleet does not list.
  testWidgets('a block\'s line is typed once the shell prompts, and never sent', (tester) async {
    await start(tester);
    World.terminals.clear();
    unawaited(host.terminal(World.machines.current.name, typedLine: 'echo marker'));
    await World.settle(tester);
    final terminal = World.terminals.single;
    expect(terminal.command.single, startsWith('/'), reason: 'the person\'s shell, by its absolute path');
    expect(terminal.typed, isEmpty, reason: 'nothing typed before the shell printed its prompt');
    terminal.prints('\$ ');
    await World.settle(tester);
    terminal.prints('\$ ');
    await World.settle(tester);
    expect(terminal.typed, ['echo marker'], reason: 'typed once, without a line end');
    terminal.endsWith(0);
    await World.settle(tester);
    await tester.tap(find.byKey(const Key('unlock-done')));
    await World.settle(tester);
  }, skip: Platform.isWindows);

  // Harm: the log of a service found after the window started cannot be opened from Options.
  testWidgets('Options lists a log the block names only later', (tester) async {
    await start(tester);
    block.logFiles = ['/nowhere/service.log'];
    block.about.value = const ['Service found'];
    await World.settle(tester);
    await World.tapInView(tester, 'options-menu');
    await tester.tap(find.widgetWithText(SubmenuButton, 'Logs'));
    await World.settle(tester);
    expect(find.textContaining('service.log'), findsWidgets);
  });

  // Harm: a path a block's service names takes the desktop's opener to any file on this computer.
  testWidgets('a block\'s log outside the logs folder is refused, and nothing is opened', (tester) async {
    final scratch = Directory.systemTemp.createTempSync('block-log-link-');
    final elsewhere = File('${scratch.path}/elsewhere.log')..writeAsStringSync('not a log\n');
    final opened = <List<String>>[];
    final before = desk;
    desk = LinuxDesk(
      {'HOME': scratch.path, 'XDG_STATE_HOME': '${scratch.path}/state'},
      openAndWait: (executable, arguments) async {
        opened.add([executable, ...arguments]);
        return ProcessResult(0, 0, '', '');
      },
    );
    addTearDown(() {
      desk = before;
      scratch.deleteSync(recursive: true);
    });
    await start(tester);
    block.logFiles = [elsewhere.path];
    await World.rebuild(tester);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await World.settle(tester);
    await tester.enterText(find.byKey(const Key('command-query')), elsewhere.path);
    await World.settle(tester);
    await tester.tap(find.widgetWithText(ListTile, 'Open the log of One: ${elsewhere.path}'));
    await World.settle(tester);
    expect(find.textContaining('The log of One is refused'), findsWidgets);
    expect(opened, isEmpty);
  });
}
