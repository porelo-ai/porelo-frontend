import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';
import 'package:xterm/xterm.dart';

import '../features/support/world.dart';

/// A terminal no longer shown, whose keyboard node the page after it goes on with.
void main() {
  // Harm: a key meant for the window is swallowed by a console shown before, so Return and every shortcut do nothing.
  testWidgets('after the consoles were shown, Return in a menu runs its entry and nothing reaches an agent', (
    tester,
  ) async {
    Task task(String name) => World.aConversingTask(name, 'demo', 'talk');
    await World.startBackend([task('porelo-demo-a'), task('porelo-demo-b')]);
    await World.startApp(tester);
    await tester.tap(find.text('Running').first);
    await World.settle(tester);
    final console = World.terminals.single;
    await tester.tap(find.text('List').first);
    await World.settle(tester);
    final before = [...console.typed];

    World.machines.of(World.machines.current).selectTask('porelo-demo-b');
    await World.settle(tester);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await World.settle(tester);
    expect(find.byKey(const Key('command-query')), findsOneWidget, reason: 'Ctrl+K opens the finder');
    await tester.enterText(find.byKey(const Key('command-query')), 'Open chat');
    await World.settle(tester);
    await tester.tap(find.widgetWithText(ListTile, 'Open chat'));
    await World.settle(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await World.settle(tester);

    expect(find.text('The chat was not opened'), findsOneWidget, reason: 'no Element here, so the try is said');
    expect(console.typed, before, reason: 'what the console was sent after it was left');
  });

  for (final keysOnly in [false, true]) {
    // Harm: the same, wherever a terminal gives its keyboard node to what is shown next.
    testWidgets('a terminal taken away hears no key of what takes its node, hardware keys only $keysOnly', (
      tester,
    ) async {
      final node = FocusNode();
      addTearDown(node.dispose);
      final sent = <String>[];
      final terminal = Terminal(onOutput: sent.add);
      Widget page({required bool shown}) => MaterialApp(
        home: Scaffold(
          body: shown
              ? TerminalView(terminal, focusNode: node, autofocus: true, hardwareKeyboardOnly: keysOnly)
              : Focus(focusNode: node, child: const Text('the page')),
        ),
      );
      await tester.pumpWidget(page(shown: true));
      node.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(sent, ['\r'], reason: 'shown, the terminal takes the key');

      await tester.pumpWidget(page(shown: false));
      node.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      expect(sent, ['\r'], reason: 'no longer shown, it takes none');
    });
  }
}
