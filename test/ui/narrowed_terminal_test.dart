import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/ui/unlock_terminal.dart';
import 'package:xterm/xterm.dart';

import '../features/support/world.dart';

/// The rows a terminal shows now, without those above its screen.
List<String> _screen(Terminal terminal) => [
  for (var row = terminal.buffer.scrollBack; row < terminal.buffer.lines.length; row++)
    terminal.buffer.lines[row].getText(),
];

/// The row and column the cursor stands at, counted from the first row kept.
(int, int) _cursor(Terminal terminal) => (terminal.buffer.absoluteCursorY, terminal.buffer.cursorX);

void main() {
  // Harm: a person asked for a password reads only the end of the question, and types one that was not asked for.
  testWidgets('a question asked in a terminal keeps its beginning once the window is made narrow', (tester) async {
    const question = 'Enter password to unlock /home/rowan/Documents/passwords/work/organization-owner.kdbx: ';
    tester.view.physicalSize = const Size(1280, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late FakeTerminal far;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => unawaited(
              runInATerminal(
                context,
                title: 'Give',
                explanation: 'Type it.',
                machine: Machine.local(),
                command: const ['ask'],
                open: (executable, arguments, {int columns = 80, int rows = 24, bool echo = true}) =>
                    far = FakeTerminal([executable, ...arguments]),
              ),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await World.settle(tester);
    far.prints(question);
    await World.settle(tester);
    tester.view.physicalSize = const Size(390, 844);
    await World.settle(tester);
    final terminal = tester.widget<TerminalView>(find.byKey(const Key('unlock-terminal'))).terminal;
    expect(_screen(terminal).join(), startsWith('Enter password to unlock'));
    expect(terminal.buffer.currentLine.getText(), contains('kdbx: '), reason: 'the answer goes behind the question');
    await tester.pumpWidget(const SizedBox());
    await World.settle(tester);
  });

  test('made narrow, the cursor stays behind the last word, also where rows scrolled away before', () {
    for (final above in [0, 2, 30]) {
      final terminal = Terminal(maxLines: 200)..resize(60, 10);
      terminal.write('${'line\r\n' * above}Password for the long name of a server: ');
      terminal.resize(12, 10);
      final (row, column) = _cursor(terminal);
      expect(terminal.buffer.lines[row].getText().substring(0, column), 'er: ', reason: '$above rows above');
      terminal.write('x');
      expect(terminal.buffer.currentLine.getText(), startsWith('er: x'), reason: '$above rows above');
      expect(_screen(terminal).join(), contains('Password for'), reason: '$above rows above');
      terminal.resize(60, 10);
      expect(terminal.buffer.currentLine.getText(), 'Password for the long name of a server: x');
      expect(_cursor(terminal).$2, 41, reason: '$above rows above');
    }
  });

  // Harm: what a program writes at a place it chose lands in the next row.
  test('made narrow, a cursor put behind the text stays in its row', () {
    final terminal = Terminal(maxLines: 200)..resize(20, 4);
    terminal.write('ab界\x1b[1;16H');
    terminal.resize(8, 4);
    terminal.write('x');
    expect(terminal.buffer.lines[0].getCodePoint(7), 'x'.codeUnitAt(0));
    expect(terminal.buffer.lines[1].getText(), isEmpty);
  });

  // Harm: behind a tab, what is typed next lands far behind the text or in the next row.
  test('made narrow, the cursor stays behind the text also where a tab left empty cells', () {
    for (final (text, width, place) in [
      ('a\tbcdefghij', 8, (2, 1)),
      ('a\t界界界', 9, (1, 6)),
      ('a\x1b[1;3H界bcd', 3, (2, 2)),
    ]) {
      final terminal = Terminal(maxLines: 200)..resize(20, 6);
      terminal.write(text);
      terminal.resize(width, 6);
      expect(_cursor(terminal), place, reason: text);
    }
  });

  test('made narrow, what stands below the cursor stays, and only empty rows go', () {
    final terminal = Terminal(maxLines: 200)..resize(20, 4);
    terminal.write('abcdefghijklmnop\r\nsecond\r\nthird\r\nfourth\x1b[1;1H');
    terminal.resize(8, 4);
    final all = [for (var row = 0; row < terminal.buffer.lines.length; row++) terminal.buffer.lines[row].getText()];
    expect(all, ['abcdefgh', 'ijklmnop', 'second', 'third', 'fourth']);
  });
}
