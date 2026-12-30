import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/earlier_output.dart';

import '../features/support/world.dart';
import '../support/session_recording.dart';

/// What an earlier output holds and where it stops, read from the model against the stand-in machine.
void main() {
  const task = 'porelo-billing-shell';
  late FakeBackend backend;

  setUp(() => backend = FakeBackend(<Task>[]));

  EarlierOutput earlier(int held) {
    final output = EarlierOutput(backend: backend, task: task, heldLines: held);
    addTearDown(output.dispose);
    return output;
  }

  /// The terminal's own lines, then the first of the recording, as a reader who reaches the oldest line asks for them.
  Future<void> bothOf(EarlierOutput output) async {
    await output.more();
    await output.more();
  }

  // Harm: opening waits for pages nobody asked for, or lines the terminal dropped are never offered, on a guess that it
  // still holds everything.
  test('the terminal’s lines come alone, and the recording is read as soon as more is asked for', () async {
    final recorded = <String>[for (var i = 0; i < 3000; i++) 'output $i'];
    backend.recordings[task] = SessionRecording(recorded);
    backend.screens[task] = Screen(of: '', lines: recorded.sublist(2800), live: true);
    final output = earlier(10000);
    await output.more();
    expect(output.lines, recorded.sublist(2800));
    expect(output.end, EarlierEnd.more);
    expect(backend.screenBeforeSizes[task], isNull, reason: 'the recording is not asked yet');
    await output.more();
    expect(output.lines, recorded.sublist(2000));
  });

  // Harm: a machine that keeps no recording is asked for one, and refuses it in place of saying that nothing is kept.
  test('where no recording is kept, none is asked for', () async {
    backend.screens[task] = const Screen(of: '', lines: <String>['only line'], live: true);
    final output = earlier(10);
    await bothOf(output);
    expect(output.lines, <String>['only line']);
    expect(output.end, EarlierEnd.notKept);
    expect(backend.screenBeforeSizes[task], isNull);
  });

  // Harm: under an agent that redraws its whole screen the person reads that nothing older is kept, and gives up on what
  // the agent itself still scrolls to; or a new shell is said to be such an agent.
  test('a program that never ended a line is said to keep its older output itself, a lone prompt is not', () async {
    final unended = SessionRecording(const <String>[]);
    expect(unended.end, 0);
    backend.recordings[task] = unended;
    backend.screens[task] = Screen(of: unended.of, lines: const <String>['  79', '  80', '', '❯'], live: true);
    final agent = earlier(10);
    await bothOf(agent);
    expect(agent.lines, hasLength(4));
    expect(agent.end, EarlierEnd.byTheProgram);

    backend.screens[task] = Screen(of: unended.of, lines: const <String>['me@there: '], live: true);
    final shell = earlier(10);
    await bothOf(shell);
    expect(shell.end, EarlierEnd.start);
  });

  // Harm: the blank lines a program ended with, which the terminal leaves out, stop the match, and all lines stand twice.
  test('blank lines at the recording’s end do not keep the shared lines from matching', () async {
    final recorded = <String>[for (var i = 0; i < 20; i++) 'output $i'];
    backend.recordings[task] = SessionRecording(<String>[...recorded, for (var i = 0; i < 1200; i++) '  ']);
    backend.screens[task] = Screen(of: '', lines: recorded.sublist(10), live: true);
    final output = earlier(10);
    await bothOf(output);
    expect(output.lines, recorded);
    expect(output.mayOverlap, isFalse);
  });

  // Harm: words of the recording run together, since it was asked for without the moves of the cursor over the gaps.
  test('a page of the recording keeps the gaps the cursor was moved over', () async {
    backend.recordings[task] = SessionRecording(<String>['one\x1b[3Ctwo', 'last']);
    final output = earlier(1);
    await bothOf(output);
    expect(output.lines, <String>['one   two', 'last']);
  });

  // Harm: a new session whose recording grew past the old position is mixed with the previous session or refused.
  test('NoSuchLog starts again from Screen, says so and keeps only the new recording', () async {
    final old = SessionRecording(<String>[for (var i = 0; i < 3000; i++) 'old output $i']);
    backend.recordings[task] = old;
    final output = earlier(1);
    await bothOf(output);
    expect(output.lines, old.lines.sublist(2000));
    expect(output.replaced, isFalse);
    final newest = SessionRecording(<String>[for (var i = 0; i < 6000; i++) 'new output $i']);
    backend.recordings[task] = newest;

    await output.more();

    expect(backend.screensAsked[task], 2);
    expect(output.lines, newest.lines.sublist(5999), reason: 'the old session is replaced');
    expect(output.replaced, isTrue);
    expect(output.end, EarlierEnd.more);
    expect(output.problem, isNull);
    await output.more();
    expect(output.lines, newest.lines.sublist(5000), reason: 'the line both share is there once');
    final asked = backend.screenBeforeAsked[task]!;
    expect(asked.last, (of: newest.of, before: newest.end));
    expect(asked[asked.length - 2].of, old.of, reason: 'the old position retains its old name until refused');
  });

  // Harm: a failed Screen during replacement leaves old output to be prepended to the new session on retry.
  test('retrying a failed replacement Screen still discards the previous recording', () async {
    backend.recordings[task] = SessionRecording(<String>[for (var i = 0; i < 3000; i++) 'old output $i']);
    final output = earlier(1);
    await bothOf(output);
    final held = output.lines;
    final newest = SessionRecording(<String>[for (var i = 0; i < 6000; i++) 'new output $i']);
    backend.recordings[task] = newest;
    backend.screenRefusals[task] = const Disconnected('the recording could not be read');
    await output.more();
    expect(output.end, EarlierEnd.failed);
    expect(output.lines, held, reason: 'what was read stays until a new Screen answers');
    backend.screenRefusals.remove(task);

    await output.retry();

    expect(output.lines, newest.lines.sublist(5999));
    expect(output.replaced, isTrue);
    expect(output.problem, isNull);
    await output.more();
    expect(output.lines, newest.lines.sublist(5000));
    expect(output.end, EarlierEnd.more);
    expect(backend.screenBeforeAsked[task]!.last, (of: newest.of, before: newest.end));
  });

  // Harm: a repeatedly replaced recording loops on Screen forever instead of saying why it could not be read.
  test('a recording that changes again during recovery stops with the daemon refusal', () async {
    backend.recordings[task] = SessionRecording(<String>['a', 'b']);
    backend.screenBeforeRefusals[task] = const DaemonRefusal('NoSuchLog');
    final output = earlier(1);

    for (var i = 0; i < 9 && output.end == EarlierEnd.more; i++) {
      await output.more();
    }

    expect(output.end, EarlierEnd.failed);
    expect(output.problem, contains('NoSuchLog'));
    expect(backend.screensAsked[task], 2);
    expect(backend.screenBeforeSizes[task], hasLength(2));
  });

  // Harm: a recording of a million lines is held whole, and the window's memory grows without bound.
  test('it stops at its limit, says it is full and asks for no more', () async {
    backend.recordings[task] = SessionRecording(<String>[for (var i = 0; i < 60000; i++) 'output $i']);
    final output = earlier(10);
    for (var i = 0; i < 80 && output.end == EarlierEnd.more; i++) {
      await output.more();
    }
    expect(output.end, EarlierEnd.full);
    expect(output.lines.length, inInclusiveRange(EarlierOutput.mostLines, EarlierOutput.mostLines + 1000));
    final asked = backend.screenBeforeSizes[task]!.length;
    await output.more();
    expect(backend.screenBeforeSizes[task]!.length, asked, reason: 'nothing is asked for once it is full');
  });

  // Harm: an empty page that is not the start is asked for again for ever, or is shown as the start.
  test('an empty page that is not the start is a failure, asked for once', () async {
    backend.recordings[task] = SessionRecording(<String>['a', 'b']);
    backend.screenBeforeEmptyNotAtStart.add(task);
    final output = earlier(1);
    await bothOf(output);
    expect(output.end, EarlierEnd.failed);
    expect(output.problem, contains('empty page'));
    expect(backend.screenBeforeSizes[task], hasLength(1));
  });

  // Harm: a first page that the terminal's lines cover entirely shows nothing older and no way on, though older pages
  // exist.
  test('a first page that matches the screen entirely is dropped and the next page is taken whole', () async {
    final recorded = <String>[for (var i = 0; i < 3000; i++) 'output $i'];
    backend.recordings[task] = SessionRecording(recorded);
    final output = earlier(1000);
    await bothOf(output);
    expect(output.lines, recorded.sublist(1000), reason: 'the terminal’s own and the page before the dropped one');
    expect(output.mayOverlap, isFalse);
    expect(output.end, EarlierEnd.more);
  });

  // Harm: lines of a recording that the screen covers are shown again when the whole recording is the screen.
  test('a recording the screen covers entirely adds nothing to the terminal’s lines', () async {
    backend.recordings[task] = SessionRecording(<String>[for (var i = 0; i < 30; i++) 'output $i']);
    final output = earlier(30);
    await bothOf(output);
    expect(output.lines, <String>[for (var i = 0; i < 30; i++) 'output $i']);
    expect(output.end, EarlierEnd.start);
  });

  // Harm: one huge recorded line is held whole, and memory is bounded by lines only in name.
  test('a huge recorded line is held cut', () async {
    backend.recordings[task] = SessionRecording(<String>['x' * 100000, 'y']);
    final output = earlier(1);
    await bothOf(output);
    expect(output.lines.first.length, lessThan(mostLineCharacters + 100));
  });

  // Harm: a terminal holding more than one page of the recording's newest lines shows them twice, because the match was
  // only looked for in the first page.
  test('a terminal holding 2,500 lines whose recording ends with them shows each once and no divider', () async {
    final recorded = <String>[for (var i = 0; i < 6000; i++) 'output $i'];
    backend.recordings[task] = SessionRecording(recorded);
    final output = earlier(2500);
    await bothOf(output);
    expect(output.lines, recorded.sublist(3000), reason: 'each line once, in order');
    expect(output.matched, 2500);
    expect(output.mayOverlap, isFalse);
  });

  // Harm: one line that differs in the middle drops everything older than it, or shows everything after it again.
  test(
    'a line that differs ends the match: later lines are dropped, the line and those before it show whole',
    () async {
      final recorded = <String>[for (var i = 0; i < 6000; i++) 'output $i'];
      backend.recordings[task] = SessionRecording(recorded);
      final held = <String>[...recorded.sublist(3500)];
      held[1000] = 'redrawn differently';
      backend.screens[task] = Screen(of: '', lines: held, live: true);
      final output = earlier(2500);
      await bothOf(output);
      expect(output.lines, <String>[
        ...recorded.sublist(4000, 4501),
        ...held,
      ], reason: 'of the recording the differing line and those before it');
      expect(output.matched, 1499);
      expect(output.mayOverlap, isTrue);
    },
  );

  // Harm: words run together, since programs move the cursor over a gap instead of writing blanks.
  test('a recorded line keeps the gaps the program moved the cursor over', () {
    const esc = '\x1b';
    expect(
      recordedLine('$esc[2m⏵⏵$esc[1Cbypass$esc[1Cpermissions$esc[Con$esc[0m$esc[3C(shift+tab)\r'),
      '⏵⏵ bypass permissions on   (shift+tab)',
    );
    expect(recordedLine('one$esc[10Gtwo'), 'one      two');
    expect(recordedLine('one$esc[2;1Htwo'), 'one two', reason: 'words of two rows stay apart');
    expect(recordedLine('10 %\r20 %'), '20 %', reason: 'what was written over is gone');
    expect(recordedLine('a long line\rshort$esc[K'), 'short');
    expect(recordedLine('$esc]8;;https://example.org\x07link$esc]8;;\x07 $esc]0;title$esc\\end'), 'link end');
    expect(recordedLine('$esc[999999999Cx').length, lessThanOrEqualTo(mostLineCharacters + 1));
  });

  // Harm: a recorded line reads as text the terminal never showed.
  test('a recorded line is drawn in the terminal’s cells', () {
    const esc = '\x1b';
    expect(recordedLine('abc$esc[2D$esc[1KX'), ' Xc', reason: 'erased to the start of the line');
    expect(recordedLine('a\tb\rxy'), 'xy      b', reason: 'a tab goes to the next stop');
    expect(recordedLine('abcdef$esc[5D$esc[2P'), 'adef');
    expect(recordedLine('abcdef$esc[5D$esc[2@XY'), 'aXYbcdef');
    expect(recordedLine('abcdef$esc[5D$esc[2X'), 'a  def');
    expect(recordedLine('日本$esc[5Gx'), '日本x', reason: 'each is two cells wide');
    expect(recordedLine('日本$esc[2Gx'), ' x本', reason: 'half of a wide one written over takes the other half');
    expect(recordedLine('e\u0301a$esc[2Gx'), 'e\u0301x', reason: 'a mark takes no cell of its own');
    expect(recordedLine('abc$esc[2D$esc[2 @$esc[?1Kx'), 'axc', reason: 'what it does not know is ignored');
  });

  // Harm: one line of millions of characters is drawn whole before it is cut, and the window runs out of memory.
  test('drawing a huge recorded line stores no more than is shown and counts the rest', () {
    const shown = mostLineCharacters;
    final cut = '${'x' * shown} … (${3000000 - shown} more characters not shown)';
    expect(recordedLine('x' * 3000000), cut);
    expect(recordedLine('${'x' * 3000000}\r${'x' * 3000000}'), cut, reason: 'what is written over counts once');
    expect(recordedLine('a${'\u0301' * 3000000}').length, lessThan(shown + 100));
    expect(recordedLine('日' * 5000), cutLine('日' * 5000), reason: 'as the terminal’s own line is cut');
  });
}
