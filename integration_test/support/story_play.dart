import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/src/app/pty.dart';
import 'package:xterm/xterm.dart';

import 'e2e.dart';
import 'idea_walk.dart';
import 'rehearsal.dart';
import 'remote.dart';

/// What the steps of a played story share: the work they started, its terminal in the window and the terminal on the
/// machine beside it. A story is played by `tool/play_story.sh` on the test machine itself, or by
/// `tool/e2e_on_macos.sh` from a Mac, over ssh.
abstract final class Played {
  /// The project the story's work is in, made by the story and removed again.
  static const project = 'e2e-term';

  /// The work's name within the project.
  static const task = 'term';

  /// The work's container as porelo lists it, once it does.
  static String? container;

  /// The work's terminal in the window, once it shows.
  static Terminal? ofTheWork;

  /// Every line typed or pasted into the work, in order, for the step that reads what the work received.
  static final List<String> typed = [];

  /// The terminal on the machine beside the window, once it is opened.
  static TerminalOnTheMachine? beside;

  /// How the agent of the work was ended, each part with its time, for a step that fails on what came of it.
  static final List<String> ending = [];

  /// The reach of the work for a host nobody declared, while it runs.
  static Process? reach;

  /// The steps that failed and were gone past, each with what was asked and got: a run without a steps file has the
  /// test's own failure alone to say it.
  static final List<String> failed = [];
}

/// Runs one step of a played story: a picture of the window where it fails, and one line in the steps file the driver
/// reads, `PORELO_STORY_STEPS`: `OK <n> [<leans on>] <words>`, or `FAIL <n> [<leans on>] <words>: <why>` with what
/// was asked and got.
///
/// [step] starts with its number in the feature. [leansOn] names in one word the part of Porelo the step needs beyond
/// what is there for every story, so a driver told that part is missing can say the failure was expected. Where
/// [goesOn], the steps after it do not stand on it: its failure is noted and the story plays on, and the scenario
/// fails once it ended.
///
/// Where `LIMA_TEST_TIMES` names a file, each step adds what it took, or after how long it failed, as a row of a table.
Future<void> played(
  WidgetTester tester,
  String step,
  Future<void> Function() body, {
  String? leansOn,
  bool goesOn = false,
}) async {
  final words = leansOn == null ? step : step.replaceFirst(' ', ' [$leansOn] ');
  final took = Stopwatch()..start();
  try {
    await pictured(tester, body, name: 'step-${step.split(' ').first}');
  } catch (failure) {
    _note('FAIL $words: ${'$failure'.replaceAll('\n', ' | ')}');
    _noteTheTime(step, 'failed after ${took.elapsed.inSeconds} s');
    _keepTheTerminalBeside(step.split(' ').first);
    if (!goesOn) rethrow;
    if (Played.failed.isEmpty) {
      addTearDown(() {
        if (Played.failed.isNotEmpty) {
          throw TestFailure('steps failed and were gone past:\n${Played.failed.join('\n')}');
        }
      });
    }
    Played.failed.add('$words: $failure');
    return;
  }
  _note('OK $words');
  _noteTheTime(step, '${took.elapsed.inSeconds} s');
}

void _noteTheTime(String step, String time) {
  final into = Platform.environment['LIMA_TEST_TIMES'] ?? '';
  if (into.isEmpty) return;
  final words = step.substring(step.indexOf(' ') + 1);
  debugPrint('$words: $time');
  File(into).writeAsStringSync('| $words | $time |\n', mode: FileMode.append, flush: true);
}

void _note(String line) {
  final into = Platform.environment['PORELO_STORY_STEPS'] ?? '';
  if (into.isNotEmpty) File(into).writeAsStringSync('$line\n', mode: FileMode.append, flush: true);
}

/// What the terminal on the machine showed when a step failed, beside the window's picture: it is not in the window.
/// What it last received, and when it was read, is printed, so a change that never arrived is told from one not shown.
void _keepTheTerminalBeside(String number) {
  final into = Platform.environment['PORELO_REHEARSAL_SHOTS'] ?? '';
  final beside = Played.beside;
  if (beside != null) debugPrint('step $number, the terminal on the machine:\n${beside.record}');
  if (into.isEmpty || beside == null) return;
  try {
    Directory(into).createSync(recursive: true);
    File('$into/step-$number-terminal-on-the-machine.txt').writeAsStringSync(beside.text);
  } on FileSystemException catch (missed) {
    debugPrint('no copy of the terminal on the machine: $missed');
  }
}

/// A terminal on the test machine as a person opens one beside the window: a login shell under a pseudoterminal of
/// its own, drawn by the same terminal the window draws with, so what it shows can be read as a person reads it.
class TerminalOnTheMachine {
  TerminalOnTheMachine._(this._channel, this.terminal);

  /// Opens it, at [columns] by [rows]: a login shell in place where the test machine is this one, over ssh otherwise.
  static TerminalOnTheMachine open({int columns = 120, int rows = 30}) {
    final terminal = Terminal(maxLines: 2000)..resize(columns, rows);
    final channel = E2e.host == 'localhost'
        ? Pty.start('bash', ['-l'], columns: columns, rows: rows)
        : Pty.start('ssh', ['-tt', ...E2e.ssh, E2e.host], columns: columns, rows: rows);
    final opened = TerminalOnTheMachine._(channel, terminal);
    terminal.onOutput = channel.send;
    opened._reading = channel.output.transform(const Utf8Decoder(allowMalformed: true)).listen((words) {
      opened._note('received ${jsonEncode(words)}');
      terminal.write(words);
    });
    return opened;
  }

  final SessionChannel _channel;

  /// What draws it.
  final Terminal terminal;

  StreamSubscription<String>? _reading;

  final List<String> _record = [];

  /// Whether it is recorded: only while the watch runs, since a build's log is public and what a login prints is not
  /// the story's to know.
  bool recorded = false;

  /// The last of what it received, escapes written out, and of its readings, in order, each with its time.
  String get record => _record.join('\n');

  void _note(String what) {
    if (!recorded) return;
    _record.add('${DateTime.now().toUtc().toIso8601String()} $what');
    if (_record.length > 400) _record.removeAt(0);
  }

  /// Everything it shows, its scrollback with it, each line without its trailing blanks.
  String get text => lines.join('\n');

  /// The lines it shows, its scrollback with them.
  List<String> get lines => read();

  /// Those lines; [asked] is what they are held against, for the record.
  List<String> read([String asked = '']) {
    _note('read $asked'.trimRight());
    return terminal.buffer.getText().split('\n').map((each) => each.trimRight()).toList();
  }

  /// Types [words] and presses Enter.
  void say(String words) {
    terminal.textInput(words);
    terminal.keyInput(TerminalKey.enter);
  }

  /// Ends the shell and the terminal with it.
  Future<void> close() async {
    await _reading?.cancel();
    await _channel.close();
  }
}

/// The story's work as porelo lists it now, or null where it lists none.
Future<Map<String, dynamic>?> theWork() async => (await tasksOf(Played.project, run: inThePlayedAccount)).firstOrNull;

/// Runs [script] in the login shell of the account the story is played in, on the test machine: in place where that is
/// this computer, over ssh otherwise.
Future<String> inThePlayedAccount(String script) =>
    E2e.host == 'localhost' ? inTheAccount(script) : onTheTestMachine(_inALoginShell(script));

String _inALoginShell(String script) =>
    'export XDG_RUNTIME_DIR="\${XDG_RUNTIME_DIR:-/run/user/\$(id -u)}"\nexec bash -lc ${_quoted(script)} </dev/null\n';

String _quoted(String words) => "'${words.replaceAll("'", r"'\''")}'";

String _inTheContainer(String container, String script, {String user = 'root'}) =>
    'podman exec --user $user ${_quoted(container)} sh -c ${_quoted(script)}';

/// Runs [script] in the work's container as [user] there, and answers what it printed. The agent runs as `agent`, whose
/// files root there cannot read; the terminal session is root's.
Future<String> inTheWork(String script, {String user = 'root'}) async {
  final container = Played.container ?? fail('no work was started');
  return inThePlayedAccount(_inTheContainer(container, script, user: user));
}

/// Starts [script] in the work's container as [user] there and leaves it running, for a step that looks on meanwhile.
Future<Process> startedInTheWork(String script, {String user = 'root'}) async {
  final container = Played.container ?? fail('no work was started');
  final command = _inTheContainer(container, script, user: user);
  return E2e.host == 'localhost'
      ? Process.start('sh', ['-c', 'exec $command'], environment: {'XDG_RUNTIME_DIR': await theAccountsRuntime()})
      : Process.start('ssh', [...E2e.ssh, E2e.host, command]);
}

/// What the work's terminal session shows on the machine, its history with it: read from the session itself, never
/// from the window.
Future<List<String>> theSessionOfTheWork() async =>
    (await inTheWork('tmux -S /run/porelo-tmux/tmux capture-pane -p -J -S -2000 -t porelo'))
        .split('\n')
        .map((each) => each.trimRight())
        .toList();

/// The work's row in `porelo task list --json` as the machine lists it now: its name, its state and its activity as the
/// printed list shows them, or null where it lists none. A listing whose format changed fails the step, naming the field.
Future<({String name, String state, String activity})?> theListedRow() async {
  final printed = await inThePlayedAccount('porelo task list --json');
  for (final task in listedAsJson(printed, const <String>['display', 'project', 'state', 'activity'], under: 'tasks')) {
    if (textOf(task, 'project') == Played.project) {
      return (
        name: textOf(task, 'display'),
        state: printedState(textOf(task, 'state')),
        activity: textOf(task, 'activity').toLowerCase().replaceAll('_', ' '),
      );
    }
  }
  return null;
}

/// The container's state [state] as `porelo task list` prints it in its STATE column: an exit up to its code,
/// `Exited (143)`, otherwise the first word, and past 18 characters cut to 17 and an ellipsis.
String printedState(String state) {
  final code = state.startsWith('Exited (') ? state.indexOf(')') : -1;
  final shortened = code > 0 ? state.substring(0, code + 1) : state.trim().split(' ').first;
  return shortened.length <= 18 ? shortened : '${shortened.substring(0, 17)}…';
}

/// Whether [line] of the watch is the heading of its table.
bool isTheHeading(String line) => line.trimLeft().startsWith('NAME ');

/// Whether [line] holds [name] as a word of its own, as a short name also stands inside others.
bool namesIt(String line, String name) => RegExp('(^|[^\\w-])${RegExp.escape(name)}(?![\\w-])').hasMatch(line);

/// The first word of a state as porelo words it, without the age it may carry: `Up`, `Exited`, `done`.
String stateWord(String state) => state.split(' ').first;

/// Waits until the watch on the terminal beside shows the work's row as `porelo task list` prints it, the age left
/// out, and answers that row; at most [within]. Each try reads the listing again, since the work may move between.
Future<({String name, String state, String activity})> untilTheWatchShowsTheRow(
  WidgetTester tester, {
  Duration within = const Duration(seconds: 60),
  bool Function(({String name, String state, String activity}) row)? wanted,
}) async {
  final beside = Played.beside ?? fail('no terminal on the machine was opened');
  ({String name, String state, String activity})? row;
  var shown = <String>[];
  final by = DateTime.now().add(within);
  while (true) {
    row = await theListedRow();
    shown = beside.read(row == null ? 'while none was listed' : 'while listed ${row.state} ${row.activity}');
    if (row != null && (wanted == null || wanted(row))) {
      final listed = row;
      final seen = shown.any(
        (line) =>
            namesIt(line, listed.name) &&
            line.contains(Played.project) &&
            line.contains(stateWord(listed.state)) &&
            line.contains(' ${listed.activity} '),
      );
      if (seen) return listed;
    }
    if (DateTime.now().isAfter(by)) {
      fail(
        'asked for the row porelo task list prints for ${Played.project} on the watch within ${within.inSeconds}s; '
        'porelo task list --json listed ${row == null ? 'no such row' : '${row.name} ${row.state} ${row.activity}'}, the watch showed: '
        '${shown.where((each) => each.isNotEmpty).join(' / ')}',
      );
    }
    await pumpFor(tester, const Duration(seconds: 2));
  }
}

/// Sends the key [key] with Ctrl held to what has the keyboard, as the keyboard sends it.
Future<void> pressWithCtrl(WidgetTester tester, LogicalKeyboardKey key, {bool shift = false}) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  try {
    await tester.sendKeyEvent(key);
  } finally {
    if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  }
  await pumpFor(tester);
}

/// Notes [what] of how the agent of the work was ended, with its time.
void noteTheEnding(String what) => Played.ending.add('${DateTime.now().toUtc().toIso8601String()} $what');

/// Prints what became of the work's agent: how it was ended, what the work's terminal in the window shows, porelo's row
/// of the work, the programs in its container by their names alone, and the last lines of porelod's log that name it.
/// Each part is asked on its own, so one that cannot be read keeps none of the others back.
Future<void> printWhatBecameOfTheAgent() async {
  final container = Played.container ?? '';
  Future<void> part(String what, FutureOr<String> Function() ask) async {
    String said;
    try {
      said = await Future.sync(ask).timeout(const Duration(seconds: 20));
    } catch (missed) {
      said = 'not read: $missed';
    }
    debugPrint('${DateTime.now().toUtc().toIso8601String()} $what:\n${withoutSecrets(said)}');
  }

  await part('how the agent was ended', () => Played.ending.join('\n'));
  await part("the work's terminal in the window", () {
    final lines = (Played.ofTheWork?.buffer.getText() ?? 'none').split('\n').map((each) => each.trimRight());
    final said = lines.where((each) => each.isNotEmpty).toList();
    return said.skip(max(0, said.length - 20)).join('\n');
  });
  await part('porelo task list --json', () async => jsonEncode(await theWork()));
  // Names alone: a command line may hold what a log must not.
  await part('the programs in the container', () => inTheWork('cat /proc/[0-9]*/comm 2>/dev/null | sort | uniq -c'));
  // A machine rented for a run starts porelod with its output in a file, an installed one in the journal, whose own
  // podman lines say nothing of the work.
  await part(
    "porelod's log of the work",
    () => inThePlayedAccount(
      '{ cat ~/porelod.log 2>/dev/null; journalctl --user -t porelod --no-pager -o cat; } '
      '2>/dev/null | grep -F -- ${_quoted(container)} | tail -n 50; '
      'journalctl --user -t porelo-steps --no-pager -o cat 2>/dev/null | grep -F -- ${_quoted(container)} | tail -n 50',
    ),
  );
}

/// [text] without what may be a secret: a token by its known beginning, and every long run of letters and digits.
String withoutSecrets(String text) => text
    .replaceAll(RegExp(r'\b(sk|gh[a-z]|github_pat|glpat|xox[a-z])[-_][\w-]+'), '<left out>')
    .replaceAll(RegExp(r'[A-Za-z0-9+/=]{32,}'), '<left out>');

/// Gives the work's terminal in the window the keyboard, as a person clicks into it.
Future<Terminal> intoTheTerminalOfTheWork(WidgetTester tester) async {
  final terminal = Played.ofTheWork ?? fail('the window showed no terminal of the work');
  final view = find.byKey(const Key('terminal'));
  if (view.evaluate().isNotEmpty) {
    await tester.tap(view.last);
    await pumpFor(tester);
  }
  return terminal;
}

/// Waits until [done] holds, at most [within]; fails with what [asked] says then, read at the end rather than at the
/// start, so it names what was last seen.
Future<void> until(
  WidgetTester tester,
  FutureOr<bool> Function() done, {
  required Duration within,
  required String Function() asked,
}) async {
  final by = DateTime.now().add(within);
  while (!await done()) {
    if (DateTime.now().isAfter(by)) fail('${asked()}, within ${within.inSeconds}s');
    await pumpFor(tester, const Duration(milliseconds: 500));
  }
}
