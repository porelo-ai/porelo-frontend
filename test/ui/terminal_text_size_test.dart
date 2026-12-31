import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/src/app/settings.dart' show Settings;
import 'package:xterm/xterm.dart';

import '../features/support/world.dart';
import '../support/session_recording.dart';

/// The size of the text in the terminals a person works in, apart from the zoom of the window.
void main() {
  const task = 'porelo-billing-shell';
  final larger = find.byKey(const Key('terminal-text-larger'));
  final smaller = find.byKey(const Key('terminal-text-smaller'));

  Future<void> start(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(1280, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await World.startBackend([World.aTask(task, 'billing')]);
    World.backend.recordings[task] = SessionRecording([
      for (var at = 0; at < 400; at++) 'line $at ${at % 3 == 0 ? 'which is long enough to break anew ' * 5 : ''}',
    ]);
    await World.startApp(tester);
    await tester.tap(find.byKey(const Key('work-view-running')));
    await World.settle(tester);
  }

  Future<void> press(WidgetTester tester, Finder button) async {
    await tester.tap(button);
    await World.settle(tester);
  }

  double drawn(WidgetTester tester) =>
      tester.widget<TerminalView>(find.byKey(const Key('terminal'))).textStyle.fontSize;

  // Harm: the program draws for a screen it no longer has, the whole window grows, or typing goes nowhere.
  testWidgets('a press changes the terminal\'s text alone, tells the machine and gives the keyboard back', (
    tester,
  ) async {
    await start(tester);
    final far = World.terminals.last;
    final [columns, rows] = far.sizes.last.split('x').map(int.parse).toList();
    expect(drawn(tester), 13);
    await press(tester, larger);
    expect(drawn(tester), 14);
    final [fewer, lower] = far.sizes.last.split('x').map(int.parse).toList();
    expect(fewer, lessThan(columns));
    expect(lower, lessThanOrEqualTo(rows));
    expect(World.settings.zoomPercent, 100);
    far.typed.clear();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(far.typed, isNotEmpty);
    await press(tester, smaller);
    expect(far.sizes.last, '${columns}x$rows');
    for (var step = 0; step < Settings.terminalTextSizes.length; step++) {
      await press(tester, larger);
    }
    expect(tester.widget<IconButton>(larger).onPressed, isNull);
    expect(tester.takeException(), isNull);
  });

  // Harm: a person who enlarges what they read loses the place they were reading.
  testWidgets('Earlier output takes the size, and the lines being read stay in view', (tester) async {
    await start(tester);
    await press(tester, larger);
    await press(tester, find.byKey(const Key('terminal-earlier-open')));
    final list = find.byKey(const Key('earlier-list'));
    await tester.drag(list, const Offset(0, 2500));
    await World.settle(tester);
    final view = tester.getRect(list);
    final lines = find.descendant(of: list, matching: find.textContaining(RegExp('^line ')));
    String middle() => tester.widgetList<Text>(lines).map((each) => each.data!).firstWhere((words) {
      final at = tester.getRect(find.text(words));
      return at.top <= view.center.dy && at.bottom >= view.center.dy;
    });
    expect(tester.widget<Text>(lines.first).style!.fontSize, 14);
    final read = middle();
    for (final button in [larger, larger, larger, larger, smaller]) {
      await press(tester, button);
      final at = tester.getRect(find.text(read));
      expect(at.bottom, greaterThan(view.top));
      expect(at.top, lessThan(view.bottom));
    }
    expect((tester.getRect(find.text(read)).center.dy - view.center.dy).abs(), lessThan(120));
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'earlier output');
  });

  // Harm: a line selected and scrolled away, or a second press at once, throws the person to another place.
  testWidgets('the lines stay in view with a selection scrolled away, and when two presses come at once', (
    tester,
  ) async {
    await start(tester);
    await press(tester, find.byKey(const Key('terminal-earlier-open')));
    final list = find.byKey(const Key('earlier-list'));
    await tester.drag(list, const Offset(0, 600));
    await World.settle(tester);
    final view = tester.getRect(list);
    final lines = find.descendant(of: list, matching: find.textContaining(RegExp('^line ')));
    String middle() => tester.widgetList<Text>(lines).map((each) => each.data!).firstWhere((words) {
      final at = tester.getRect(find.text(words));
      return at.top <= view.center.dy && at.bottom >= view.center.dy;
    });
    final mouse = await tester.startGesture(
      tester.getTopLeft(find.text(middle())) + const Offset(2, 4),
      kind: PointerDeviceKind.mouse,
    );
    await mouse.moveBy(const Offset(120, 0));
    await tester.pump();
    await mouse.up();
    await World.settle(tester);
    await tester.drag(list, const Offset(0, 1500), kind: PointerDeviceKind.trackpad);
    await World.settle(tester);
    final read = middle();
    await tester.tap(larger);
    await tester.pump();
    await tester.tap(larger);
    await tester.pump();
    await tester.tap(larger);
    await World.settle(tester);
    expect((tester.getRect(find.text(read)).center.dy - view.center.dy).abs(), lessThan(60));
  });

  // Harm: a person looks for the terminal a button is to change, where only a log is.
  testWidgets('a tab that shows a log has no such buttons', (tester) async {
    await World.startBackend([World.aTask(task, 'billing', mode: 'UNATTENDED')]);
    await World.startApp(tester);
    await tester.tap(find.byKey(const Key('work-view-running')));
    await World.settle(tester);
    expect(find.byKey(const Key('running-bar')), findsOneWidget);
    expect(larger, findsNothing);
  });
}
