import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/commands.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/ui/command_menu.dart';
import 'package:porelo_frontend/src/ui/shell/options_menu.dart';

import '../features/support/world.dart';
import '../support/sent_semantics.dart';

/// An open menu while what it is for is read again.
void main() {
  Task task(String name, {bool running = true}) => World.aConversingTask(name, 'demo', 'talk', running: running);

  /// The window with the menu of `porelo-demo-b` open on *Open chat*, as the finder opens it.
  Future<void> openOnTheChat(WidgetTester tester) async {
    await World.startBackend([task('porelo-demo-a'), task('porelo-demo-b')]);
    await World.startApp(tester);
    World.machines.of(World.machines.current).selectTask('porelo-demo-b');
    await World.settle(tester);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await World.settle(tester);
    await tester.enterText(find.byKey(const Key('command-query')), 'Open chat');
    await World.settle(tester);
    await tester.tap(find.widgetWithText(ListTile, 'Open chat'));
    await World.settle(tester);
  }

  /// The task ends meanwhile, which locks entries of the menu.
  Future<void> itEnds(WidgetTester tester) async {
    World.backend.publish([task('porelo-demo-a'), task('porelo-demo-b', running: false)]);
    await World.settle(tester);
  }

  // Harm: Return does nothing, or something else than the entry a person sees marked.
  testWidgets('Return runs the marked entry after its task changed under the open menu', (tester) async {
    await openOnTheChat(tester);
    await itEnds(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await World.settle(tester);
    expect(find.text('The chat was not opened'), findsOneWidget, reason: 'no Element here, so the try is said');
  });

  // Harm: keys meant for a submenu that closed by itself walk on to the entry that takes the task away.
  testWidgets('arrow keys in a submenu never reach the removal, whatever changes meanwhile', (tester) async {
    await openOnTheChat(tester);
    await itEnds(tester);
    for (var i = 0; i < 2; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await World.settle(tester);
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await World.settle(tester);
    expect(find.textContaining('Remove '), findsNothing);
  });

  group('one menu', () {
    late List<String> ran;
    late ValueNotifier<Set<String>> locked;

    Future<void> show(WidgetTester tester, {bool lockedFirst = false}) async {
      ran = [];
      locked = ValueNotifier({if (lockedFirst) 'first'});
      addTearDown(locked.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ValueListenableBuilder(
              valueListenable: locked,
              builder: (context, now, _) => CommandMenu(
                tooltip: 'Actions',
                commands: [
                  for (final id in ['first', 'second', 'third'])
                    Command(
                      id: id,
                      label: 'Do $id',
                      group: 'Test',
                      unavailable: now.contains(id) ? 'not now' : null,
                      run: () => ran.add(id),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      if (lockedFirst) return;
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
    }

    // Harm: the keyboard falls to another entry when the marked one is locked, and Return runs that one.
    testWidgets('a marked entry that is locked meanwhile keeps the keyboard and runs nothing', (tester) async {
      await show(tester);
      locked.value = {'second'};
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(ran, isEmpty);
      expect(find.text('Do second'), findsOneWidget, reason: 'the menu stays open');
      locked.value = {};
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(ran, ['second']);
    });

    // Harm: the keyboard jumps to an entry that was locked when the menu opened, and Return runs that one.
    testWidgets('an entry above the marked one that is freed meanwhile takes no keyboard', (tester) async {
      await show(tester, lockedFirst: true);
      locked.value = {};
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(ran, ['second']);
    });

    // Harm: a screen reader offers an entry as usable that does nothing.
    testWidgets('a marked entry that is locked meanwhile is read out as locked, with its reason', (tester) async {
      final semantics = tester.ensureSemantics();
      await show(tester);
      locked.value = {'second'};
      await tester.pumpAndSettle();
      expect(tester.sentButtons, contains('Do second\nUnavailable: not now'));
      expect(tester.sentAsUsable('Do second\nUnavailable: not now'), isFalse);
      semantics.dispose();
    });
  });

  // Harm: an entry of the options that goes while it is marked gives the keyboard to another one, and Return runs it.
  testWidgets('an entry of the open options no longer offered stays marked and runs nothing', (tester) async {
    final ran = <String>[];
    final offered = ValueNotifier(['one', 'two']);
    final settings = Settings(MemorySettingsStore());
    final button = FocusNode(), first = FocusNode();
    addTearDown(() {
      offered.dispose();
      button.dispose();
      first.dispose();
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ValueListenableBuilder(
            valueListenable: offered,
            builder: (context, now, _) => OptionsMenu(
              settings: settings,
              optionsFocus: button,
              firstChoiceFocus: first,
              commands: [
                for (final id in now)
                  Command(id: id, label: 'Do $id', group: 'Options', home: Home.appBar, run: () => ran.add(id)),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip('Options'));
    await tester.pumpAndSettle();
    for (final words in ['Do one', 'Do two']) {
      Focus.of(tester.element(find.text(words))).requestFocus();
      await tester.pumpAndSettle();
    }
    offered.value = ['one'];
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(ran, isEmpty);
    expect(find.text('Do two'), findsOneWidget);
  });
}
