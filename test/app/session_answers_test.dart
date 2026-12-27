// Not on Windows: it opens a pty with libc, as pty_test.dart says.
@TestOn('!windows')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/pty.dart';
import 'package:porelo_frontend/src/app/session.dart';

/// What a session's terminal answers by itself when the far end asks which terminal it is.
///
/// The harm: a task's tmux waits 5 seconds for that answer and takes a later one for typing, so on a slow machine the
/// agent's input line holds characters nobody typed.
void main() {
  const asks = '\x1b[c\x1b[>c';
  const answers = '\x1b[?1;2c\x1b[>0;0;0c';

  (Session, _FarEnd) open({List<String>? run}) {
    final farEnd = _FarEnd();
    final session = Session(
      task: 'porelo-default_try',
      machine: const Machine(name: 'laptop', socketPath: ''),
      run: run,
      open: (executable, arguments, {int columns = 80, int rows = 24, bool echo = true}) => farEnd,
    );
    addTearDown(session.leave);
    return (session, farEnd);
  }

  test("a task's terminal does not say which terminal it is", () async {
    final (session, farEnd) = open();
    farEnd.prints(asks);
    await pumpEventQueue();
    session.type('typed');
    expect(farEnd.received, 'typed');
  });

  test('a terminal that runs a command of its own says it', () async {
    final (_, farEnd) = open(run: const <String>['some-login']);
    farEnd.prints(asks);
    await pumpEventQueue();
    expect(farEnd.received, answers);
  });

  // The pseudoconsole stands between the window and tmux there, and may ask on its own account.
  test("on Windows a task's terminal says it to the pseudoconsole", () async {
    final before = desk;
    addTearDown(() => desk = before);
    desk = WindowsDesk(const <String, String>{'USERPROFILE': r'C:\Users\someone'});
    final (_, farEnd) = open();
    farEnd.prints(asks);
    await pumpEventQueue();
    expect(farEnd.received, answers);
  });

  test(
    'what reaches a program in tmux over a way slower than tmux waits is what was typed',
    () async {
      final folder = Directory.systemTemp.createTempSync('answers');
      addTearDown(() => folder.deleteSync(recursive: true));
      final tmux = <String>['tmux', '-f', '/dev/null', '-S', '${folder.path}/socket'];
      addTearDown(() => Process.run(tmux.first, <String>[...tmux.skip(1), 'kill-server']));
      final kept = File('${folder.path}/kept');
      late final _Slow farEnd;
      final session = Session(
        task: 'porelo-default_try',
        machine: const Machine(name: 'laptop', socketPath: ''),
        open: (executable, arguments, {int columns = 80, int rows = 24, bool echo = true}) => farEnd = _Slow(
          Pty.start(
            'env',
            <String>['-u', 'TMUX', 'TERM=xterm-256color', ...tmux, 'new-session', "cat > '${kept.path}'"],
            columns: columns,
            rows: rows,
          ),
          // tmux waits 5 seconds.
          const Duration(milliseconds: 5500),
        ),
      );
      addTearDown(session.leave);
      await farEnd.asked.future.timeout(const Duration(seconds: 10), onTimeout: () => fail('tmux asked nothing'));
      await pumpEventQueue();

      session.type('hello\r');

      final by = DateTime.now().add(const Duration(seconds: 15));
      while (!(kept.existsSync() && kept.readAsStringSync().endsWith('hello\n'))) {
        if (DateTime.now().isAfter(by)) fail('what was typed never arrived');
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      expect(kept.readAsStringSync(), 'hello\n');
    },
    skip: Process.runSync('sh', const <String>['-c', 'command -v tmux']).exitCode == 0 ? null : 'tmux is not installed',
  );
}

/// A far end that prints what it is told and keeps what it is sent.
class _FarEnd implements SessionChannel {
  final StreamController<List<int>> _printed = StreamController<List<int>>.broadcast();
  final Completer<int> _ended = Completer<int>();
  String received = '';

  void prints(String words) => _printed.add(utf8.encode(words));

  @override
  Stream<List<int>> get output => _printed.stream;

  @override
  void send(String input) => received += input;

  @override
  void resize({required int columns, required int rows}) {}

  @override
  Future<int> get ended => _ended.future;

  @override
  Future<void> close() async {
    if (!_ended.isCompleted) _ended.complete(0);
  }
}

/// A terminal whose input arrives [_late] after it was sent.
class _Slow implements SessionChannel {
  _Slow(this._pty, this._late);

  final Pty _pty;
  final Duration _late;

  /// Completes once the far end asked which terminal this is.
  final Completer<void> asked = Completer<void>();
  final StringBuffer _said = StringBuffer();

  @override
  late final Stream<List<int>> output = _pty.output.map((bytes) {
    _said.write(latin1.decode(bytes));
    if (!asked.isCompleted && '$_said'.contains('\x1b[>c')) asked.complete();
    return bytes;
  });

  @override
  void send(String input) => Timer(_late, () => _pty.send(input));

  @override
  void resize({required int columns, required int rows}) => _pty.resize(columns: columns, rows: rows);

  @override
  Future<int> get ended => _pty.ended;

  @override
  Future<void> close() => _pty.close();
}
