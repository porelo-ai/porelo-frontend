import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/earlier_output.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/session.dart';
import 'package:porelo_frontend/src/ui/session_view.dart';

import '../features/support/world.dart';
import '../support/session_recording.dart';

import 'package:porelo_frontend/src/ui/earlier_output_pane.dart';

/// A task's terminal giving its place to its earlier output from the daemon on demand, read only.
///
/// The stand-in machine serves a recording and its positions: a page asked with a position it never gave is refused.
void main() {
  const task = 'porelo-billing-shell';
  // More than a session keeps, so the daemon's recording holds lines before what the window's terminal shows.
  final recorded = <String>[for (var i = 0; i < Session.scrollback + 2500; i++) 'output $i'];

  late FakeBackend backend;
  late FocusNode focus;
  late Session session;
  late FakeTerminal channel;
  late List<String> copied;

  setUp(() {
    copied = <String>[];
    final before = copyToClipboard;
    copyToClipboard = (text) async => copied.add(text);
    addTearDown(() => copyToClipboard = before);
  });

  setUp(() {
    backend = FakeBackend(<Task>[]);
  });

  Future<void> open(WidgetTester tester, {double width = 1280, FocusOnKeyEventCallback? onKey}) async {
    tester.view.physicalSize = Size(width, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    backend.recordings[task] = SessionRecording(recorded);
    focus = FocusNode();
    addTearDown(focus.dispose);
    session = Session(
      task: task,
      machine: const Machine(name: 'laptop', socketPath: ''),
      open: (executable, arguments, {int columns = 80, int rows = 24, bool echo = true}) =>
          channel = FakeTerminal(<String>[executable]),
    );
    addTearDown(session.leave);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SessionView(session: session, focusNode: focus, backend: backend, onKey: onKey),
        ),
      ),
    );
    await tester.pump();
  }

  Future<void> askForEarlier(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('terminal-earlier-open')));
    await tester.pump();
    await tester.pump();
  }

  /// Draws the one frame more after which the lines just built can be selected.
  Future<void> linesCanBeSelected(WidgetTester tester) => tester.pump();

  String status(WidgetTester tester) => tester.widget<Text>(find.byKey(const Key('earlier-status'))).data!;

  /// Pulls the list down to its oldest line until it says how it ends.
  Future<void> scrollToTheTop(WidgetTester tester) async {
    for (
      var i = 0;
      i < 60 && !find.byKey(const Key('earlier-status')).evaluate().any((_) => !status(tester).startsWith('Loading'));
      i++
    ) {
      await tester.drag(find.byKey(const Key('earlier-list')), const Offset(0, 6000));
      await tester.pump();
      await tester.pump();
    }
    // The list builds a little more than it shows.
    await tester.drag(find.byKey(const Key('earlier-list')), const Offset(0, 6000));
    await tester.pump();
  }

  /// Goes up from just below the oldest line the terminal keeps until [line] shows.
  Future<void> showLine(WidgetTester tester, Finder line) async {
    final list = find.byKey(const Key('earlier-list'));
    final row = tester.getSize(find.descendant(of: list, matching: find.byType(Text)).last).height;
    tester
        .state<ScrollableState>(find.descendant(of: list, matching: find.byType(Scrollable)).first)
        .position
        .jumpTo((Session.scrollback - 100) * row);
    await tester.pump();
    await tester.pump();
    for (var i = 0; i < 30 && line.hitTestable().evaluate().isEmpty; i++) {
      await tester.drag(list, const Offset(0, 300));
      await tester.pump();
      await tester.pump();
    }
  }

  // Harm: the page is divided and the same lines stand twice, or the live terminal's own buffer is rewritten under the
  // person, or it is made small and the program in it redraws itself.
  testWidgets('earlier output takes the terminal’s whole place, each line once, and gives it back', (tester) async {
    await open(tester);
    session.terminal.write('what the live terminal shows\r\n');
    await tester.pump();
    final area = tester.getRect(find.byKey(const Key('terminal')));
    final size = (session.terminal.viewWidth, session.terminal.viewHeight);
    await askForEarlier(tester);

    final pane = tester.getRect(find.byKey(const Key('earlier-output')));
    expect(
      pane.top <= area.top && pane.bottom >= area.bottom && pane.left <= area.left && pane.right >= area.right,
      true,
    );
    expect(find.byKey(const Key('terminal')).hitTestable(), findsNothing, reason: 'never both');
    expect(find.text('output ${recorded.length - 1}'), findsOneWidget, reason: 'the newest line, at the bottom');
    session.terminal.write('written meanwhile\r\n');
    await tester.pump();
    expect((session.terminal.viewWidth, session.terminal.viewHeight), size, reason: 'it goes on at its size');
    await scrollToTheTop(tester);

    expect(status(tester), 'Nothing older is kept.');
    expect(find.text('output 0'), findsOneWidget, reason: 'the session’s first line is reachable');
    expect(tester.widget<Text>(find.byKey(const Key('earlier-title'))).data, contains('${recorded.length} lines'));

    await tester.tap(find.byKey(const Key('earlier-close')));
    await tester.pump();
    expect(find.byKey(const Key('earlier-output')), findsNothing);
    expect(find.byKey(const Key('terminal')).hitTestable(), findsOneWidget);
    expect(session.terminal.buffer.getText(), contains('written meanwhile'));
    expect(focus.hasFocus, isTrue, reason: 'the keyboard is the terminal’s again');
    expect(tester.takeException(), isNull);
  });

  // Harm: lines that stand twice, since the recording did not match a full terminal, read as two runs of the program.
  testWidgets('older lines that match nothing the terminal keeps are said to be the recording’s', (tester) async {
    backend.screens[task] = Screen(
      of: '',
      lines: <String>[for (var i = 0; i < Session.scrollback; i++) 'as drawn $i'],
      live: true,
    );
    await open(tester);
    await askForEarlier(tester);
    await showLine(tester, find.byKey(const Key('earlier-overlap')));
    expect(find.byKey(const Key('earlier-overlap')), findsOneWidget);
  });

  // Harm: a turn of the wheel or a page key right after a task was opened covers its terminal.
  for (final way in ['the wheel', 'a trackpad', 'PgUp', 'Shift+PgUp']) {
    testWidgets('$way at the terminal’s oldest line leaves the terminal in its place', (tester) async {
      await open(tester);
      for (final screen in ['', '\x1b[?1049h\x1b[?1000h\x1b[?1006h\x1b[Houtput            [9/9]']) {
        session.terminal.write(screen);
        await tester.pump();
        final at = tester.getCenter(find.byKey(const Key('terminal')));
        switch (way) {
          case 'the wheel':
            await tester.sendEventToBinding(PointerScrollEvent(position: at, scrollDelta: const Offset(0, -120)));
          case 'a trackpad':
            final pad = await tester.createGesture(kind: PointerDeviceKind.trackpad);
            await pad.panZoomStart(at);
            await pad.panZoomUpdate(at, pan: const Offset(0, 200));
            await pad.panZoomEnd();
          default:
            if (way.startsWith('Shift')) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
            await tester.sendKeyEvent(LogicalKeyboardKey.pageUp);
            if (way.startsWith('Shift')) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        }
        await tester.pump();
        await tester.pump();
        expect(find.byKey(const Key('earlier-output')), findsNothing);
      }
    });
  }

  // Harm: what is typed at the earlier output reaches the agent, unseen.
  testWidgets('keys typed at the earlier output reach nothing, a page key turns it and Escape goes back', (
    tester,
  ) async {
    await open(tester);
    await askForEarlier(tester);
    await tester.tapAt(tester.getCenter(find.byKey(const Key('earlier-list'))));
    focus.requestFocus();
    await tester.pump();
    final typed = channel.typed.length;
    for (final key in [LogicalKeyboardKey.keyY, LogicalKeyboardKey.enter, LogicalKeyboardKey.pageUp]) {
      await tester.sendKeyEvent(key);
    }
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(channel.typed.length, typed);
    expect(copied, isEmpty);
    expect(find.text('output ${recorded.length - 1}'), findsNothing, reason: 'the page key turned a page');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(find.byKey(const Key('earlier-output')), findsNothing);
    expect(channel.typed.length, typed, reason: 'nor does the Escape that went back');
    expect(focus.hasFocus, isTrue);
  });

  /// Presses Tab until the button [label] holds the keyboard.
  Future<void> tabTo(WidgetTester tester, String label) async {
    bool there() => Focus.of(tester.element(find.text(label))).hasPrimaryFocus;
    for (var i = 0; i < 9 && !there(); i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    expect(there(), isTrue, reason: '$label is reached by Tab');
  }

  // Harm: who has no mouse cannot read earlier output at all, or types into a terminal the pane covers.
  testWidgets('the buttons are reached by Tab, and the covered terminal never is', (tester) async {
    backend.screens[task] = const Screen(of: '', lines: <String>['only line'], live: true);
    backend.screenBeforeRefusals[task] = const DaemonRefusal('InvalidParameter');
    await open(tester);
    focus.unfocus();
    await tester.pump();
    await tabTo(tester, 'Earlier output');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('earlier-output')), findsOneWidget);

    var entered = false;
    void listen() => entered = entered || focus.hasFocus;
    focus.addListener(listen);
    final typed = channel.typed.length;
    for (var i = 0; i < 8; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    expect(entered, isFalse, reason: 'the terminal is passed over');
    await tabTo(tester, 'Try again');
    backend.screenBeforeRefusals.remove(task);
    final asked = backend.screenBeforeSizes[task]!.length;
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.pump();
    expect(backend.screenBeforeSizes[task]!.length, greaterThan(asked));
    expect(find.byKey(const Key('earlier-retry')), findsNothing);
    await tabTo(tester, 'Back to the terminal');
    expect(entered, isFalse);
    focus.removeListener(listen);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(find.byKey(const Key('earlier-output')), findsNothing);
    expect(focus.hasFocus, isTrue);
    expect(channel.typed.length, typed, reason: 'none of the keys reached the session');
  });

  // Harm: with the pane open, F6 no longer leaves the panel and Ctrl+PgUp no longer goes to the next task.
  testWidgets('the window’s own keys still arrive while the pane has the keyboard', (tester) async {
    final arrived = <LogicalKeyboardKey>[];
    await open(
      tester,
      onKey: (_, event) {
        final own = event.logicalKey == LogicalKeyboardKey.f6 || event.logicalKey == LogicalKeyboardKey.pageUp;
        if (own && event is KeyDownEvent) arrived.add(event.logicalKey);
        return own ? KeyEventResult.handled : KeyEventResult.ignored;
      },
    );
    await askForEarlier(tester);
    final typed = channel.typed.length;
    await tester.sendKeyEvent(LogicalKeyboardKey.f6);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.pageUp);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(arrived, <LogicalKeyboardKey>[LogicalKeyboardKey.f6, LogicalKeyboardKey.pageUp]);
    expect(find.text('output ${recorded.length - 1}'), findsOneWidget, reason: 'the pane did not take the key too');
    expect(channel.typed.length, typed);
  });

  // Harm: a command copied from two lines runs as one, or a blank line between two is lost.
  testWidgets('copied lines keep their ends', (tester) async {
    backend.screens[task] = const Screen(of: '', lines: <String>['first line', '', 'third', 'last line'], live: true);
    await open(tester);
    backend.recordings.remove(task);
    await askForEarlier(tester);
    await linesCanBeSelected(tester);
    final gesture = await tester.startGesture(
      tester.getTopLeft(find.text('first line')) + const Offset(1, 5),
      kind: PointerDeviceKind.mouse,
    );
    await gesture.moveTo(tester.getCenter(find.text('third')));
    await tester.pump();
    final last = find.text('last line');
    final end = tester.renderObject<RenderParagraph>(find.descendant(of: last, matching: find.byType(RichText)));
    await gesture.moveTo(
      end.localToGlobal(end.getOffsetForCaret(const TextPosition(offset: 4), Rect.zero)) + const Offset(1, 5),
    );
    await gesture.up();
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    expect(copied, <String>['first line\n\nthird\nlast']);
  });

  /// Selects text in the pane with the mouse, from its first line drawn to its last.
  Future<void> selectInThePane(WidgetTester tester) async {
    final list = tester.getRect(find.byKey(const Key('earlier-list')));
    final gesture = await tester.startGesture(list.topLeft + const Offset(40, 10), kind: PointerDeviceKind.mouse);
    await gesture.moveTo(list.topLeft + const Offset(200, 60));
    await gesture.up();
    await tester.pump();
  }

  // Harm: a selection in the pane cannot be copied by key, or Ctrl+C copies it and also interrupts the program in the
  // session.
  for (final (name, shift) in <(String, bool)>[('Ctrl+C', false), ('Ctrl+Shift+C', true)]) {
    testWidgets('$name copies what is selected in the pane and sends nothing to the session', (tester) async {
      await open(tester);
      await askForEarlier(tester);
      await linesCanBeSelected(tester);
      await selectInThePane(tester);
      final typed = channel.typed.length;

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
      if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();

      expect(copied, hasLength(1));
      expect(copied.single, contains('output '), reason: 'the pane’s lines reach the clipboard');
      expect(channel.typed.length, typed, reason: 'nothing reaches the session’s input');
    });
  }

  // Harm: a page of more than 1000 lines is asked for, which the daemon refuses, or earlier output grows by one
  // unbounded request.
  testWidgets('earlier output is asked for in pages of at most 1000 lines', (tester) async {
    await open(tester);
    await askForEarlier(tester);
    await scrollToTheTop(tester);
    final sizes = backend.screenBeforeSizes[task]!;
    expect(sizes.length, greaterThan(1), reason: 'more than one page');
    expect(sizes.every((size) => size >= 1 && size <= 1000), isTrue, reason: '$sizes');
  });

  // Harm: a machine that keeps no recording is asked for one, and its refusal reads as output that could not be read.
  testWidgets('a machine that keeps no recording says so, and no page is asked for', (tester) async {
    backend.screens[task] = const Screen(of: '', lines: <String>['only line'], live: true);
    await open(tester);
    backend.recordings.remove(task);
    await askForEarlier(tester);
    expect(find.text('only line'), findsOneWidget);
    expect(status(tester), 'Nothing older than this is kept.');
    expect(backend.screenBeforeSizes[task], isNull);
  });

  // Harm: opening asks for page after page of a recording nobody reads yet.
  testWidgets('the recording is asked for only once the oldest line is reached', (tester) async {
    await open(tester);
    await askForEarlier(tester);
    expect(find.text('output ${recorded.length - 1}'), findsOneWidget);
    expect(backend.screenBeforeSizes[task], isNull);
    await scrollToTheTop(tester);
    expect(backend.screenBeforeSizes[task], isNotEmpty);
  });

  // Harm: the lines of a new session stand under the person's eyes as if they were the one they were reading.
  testWidgets('a recording replaced while it is read is said, and the new session’s output starts at its end', (
    tester,
  ) async {
    await open(tester);
    await askForEarlier(tester);
    await showLine(tester, find.text('output ${recorded.length - 1 - Session.scrollback}'));
    expect(find.byKey(const Key('earlier-replaced')), findsNothing);
    backend.recordings[task] = SessionRecording(<String>[for (var i = 0; i < 200; i++) 'new $i']);
    for (var i = 0; i < 20 && find.byKey(const Key('earlier-replaced')).evaluate().isEmpty; i++) {
      await tester.drag(find.byKey(const Key('earlier-list')), const Offset(0, 6000));
      await tester.pump();
      await tester.pump();
    }
    expect(find.byKey(const Key('earlier-replaced')), findsOneWidget);
    expect(find.text('new 199').hitTestable(), findsOneWidget, reason: 'its newest line');
    expect(find.textContaining(RegExp('^output ')), findsNothing, reason: 'nothing of the session before');
    expect(tester.takeException(), isNull);
  });

  // Harm: a call the machine does not serve reads as the start of the session, or as nothing said, with no way to ask
  // again.
  testWidgets('a ScreenBefore answered with MethodNotImplemented is a failure that offers Try again', (tester) async {
    backend.screenBeforeRefusals[task] = const DaemonRefusal('MethodNotImplemented');
    await open(tester);
    await askForEarlier(tester);
    await scrollToTheTop(tester);
    expect(status(tester), contains('The machine refused: MethodNotImplemented'));
    expect(find.byKey(const Key('earlier-retry')), findsOneWidget);
    expect(find.textContaining('Nothing older is kept'), findsNothing);
  });

  // Harm: a refusal reads as the start of the session, and the person cannot ask again.
  testWidgets('a refusal is said with what the daemon answered, and asking again reads the page', (tester) async {
    backend.screenBeforeRefusals[task] = const DaemonRefusal('InvalidParameter');
    await open(tester);
    await askForEarlier(tester);
    await scrollToTheTop(tester);
    expect(status(tester), contains('The machine refused: InvalidParameter'));
    expect(find.textContaining('starts'), findsNothing);
    expect(find.byKey(const Key('earlier-retry')), findsOneWidget);

    backend.screenBeforeRefusals.remove(task);
    await tester.tap(find.byKey(const Key('earlier-retry')));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('earlier-retry')), findsNothing);
    await showLine(tester, find.text('output ${recorded.length - 1 - Session.scrollback}'));
    expect(
      find.text('output ${recorded.length - 1 - Session.scrollback}'),
      findsOneWidget,
      reason: 'the newest line the terminal no longer keeps is shown after the retry',
    );
  });

  // Harm: the answer to a call that was out when the pane closed is applied anyway, and asks for page after page for a
  // pane nobody sees.
  testWidgets('closing the pane while its first call is out asks for nothing more and throws nothing', (tester) async {
    final held = Completer<void>();
    backend.screenHolds[task] = held;
    await open(tester);
    await askForEarlier(tester);
    expect(status(tester), startsWith('Loading'));

    await tester.tap(find.byKey(const Key('earlier-close')));
    await tester.pump();
    held.complete();
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const Key('earlier-output')), findsNothing);
    expect(backend.screenBeforeSizes[task], isNull, reason: 'no page is asked for after it was closed');
    expect(tester.takeException(), isNull);
  });

  // Harm: at a phone's width the sentence that says how the output ends is cut off or overflows.
  testWidgets('at 390 wide the ending is said whole', (tester) async {
    backend.screenRefusals[task] = const DaemonRefusal('InvalidParameter');
    await open(tester, width: 390);
    await tester.tap(find.byKey(const Key('terminal-earlier-open')));
    await tester.pump();
    await tester.pump();
    expect(tester.takeException(), isNull, reason: 'no overflow');
    expect(status(tester), contains('The machine refused: InvalidParameter'));
    final paragraph = tester.renderObject<RenderParagraph>(
      find.descendant(of: find.byKey(const Key('earlier-status')), matching: find.byType(RichText)),
    );
    expect(paragraph.didExceedMaxLines, isFalse, reason: 'the whole sentence shows');
    expect(
      paragraph.size.height,
      greaterThan(paragraph.text.style!.fontSize! * 1.5),
      reason: 'it wraps instead of being cut',
    );
    expect(tester.getRect(find.byKey(const Key('earlier-status'))).right, lessThanOrEqualTo(390));
  });

  // Harm: a recorded line with a direction override or control characters reads as text it is not.
  test('a recorded line writes out control characters and direction overrides', () {
    expect(shownLine('rm \u202Etxt.exe\u202C ok\x07\x1b'), r'rm \u{202e}txt.exe\u{202c} ok\u{0007}\u{001b}');
    expect(shownLine('a\tb'), 'a\tb', reason: 'a tab stays');
  });

  // Harm: words hidden between characters drawn as nothing, deleted without a sign that the line held them.
  test('a recorded line writes out every character drawn as nothing', () {
    final tag = String.fromCharCode(0xe0041);
    final hidden = [0x200b, 0x2062, 0x00ad, 0xfeff, 0x3164];
    final line = 'a${hidden.map(String.fromCharCode).join('x')}x${tag}b';
    expect(shownLine(line), r'a\u{200b}x\u{2062}x\u{00ad}x\u{feff}x\u{3164}x\u{e0041}b');
  });

  test('an emoji with its variation selector stays drawn', () {
    final emoji = '\u2764${String.fromCharCode(0xfe0f)}';
    expect(shownLine('love $emoji'), 'love $emoji');
  });

  // Harm: one huge line held whole costs unbounded memory.
  test('a line is cut as it is stored', () {
    final huge = cutLine('x' * (mostLineCharacters + 10));
    expect(huge, startsWith('x' * mostLineCharacters));
    expect(huge, endsWith('(10 more characters not shown)'));
    expect(cutLine('short'), 'short');
  });
}
