@Tags(<String>['repo'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Holds the integration steps to reading porelo's listings and task status by their `--json`, never by the columns or
/// words a person reads: a printed form may change for a person, and a step reading it would then pass on what it no
/// longer finds.
void main() {
  final steps = <File>[
    if (Directory('integration_test').existsSync())
      ...Directory('integration_test')
          .listSync(recursive: true)
          .whereType<File>()
          .where((file) => file.path.endsWith('.dart') && !file.path.endsWith('_test.dart')),
  ];

  test('the integration steps were found at all', () {
    // Without this the test below passes by reading nothing.
    expect(steps, isNotEmpty);
  });

  test('a known reading of printed text is found', () {
    expect(printedReads('x=\$(porelo agents | awk \'{print \$1}\')'), <String>['porelo agents']);
    expect(printedReads("PATH=x; porelo talk held task-1');"), <String>['porelo talk held']);
    expect(printedReads('porelo task list\nporelo project list'), <String>['porelo task list', 'porelo project list']);
    expect(printedReads('has() { porelo agents | awk \'{print \$1}\' | grep -qx stub; }'), <String>['porelo agents']);
    expect(printedReads('while porelo task status x | grep -q Up; do :; done'), <String>['porelo task status']);
    expect(printedReads("'PATH=x; porelo vault list --json'"), isEmpty);
    expect(printedReads('agents=\$(porelo agents --json | porelo_listed agents name)'), isEmpty);
    expect(printedReads("beside.say('porelo task list --watch');"), isEmpty);
    expect(printedReads('/// as `porelo task list` prints it'), isEmpty);
    expect(printedReads("'11 the watch shows the work up, as porelo task list prints it',"), isEmpty);
  });

  // Harm: a step that reads a printed form through another program, or over several lines, passes the scan unseen.
  test('a known reading after a prefix or split over lines is found', () {
    const forms = <String>[
      'sudo CALL',
      'sudo -n -u agent -- CALL',
      'sudo --user=agent CALL | grep x',
      'env CALL',
      r'env -i -u LANG PATH="$HOME/my bin:$PATH" CALL',
      'LC_ALL=C CALL',
      r"x=$(LC_ALL=C PATH='/a b' CALL)",
      'echo one | xargs CALL',
      'echo one | xargs -r -n 1 CALL',
      'ssh walker@host CALL',
      r'ssh -x -o BatchMode=yes -i "$key" walker@host -- sudo -n CALL',
      'echo one;\\\n  CALL',
      'sudo \\\n  -n \\\n  CALL',
      "await run('echo one; '\n    r'CALL');",
    ];
    for (final call in ['porelo agents', 'porelo \\\n  agents', "porelo '\n    'agents"]) {
      final found = {for (final form in forms) form: printedReads(form.replaceAll('CALL', call))};
      expect(found, {
        for (final form in forms) form: ['porelo agents'],
      }, reason: call);
      final asJson = {for (final form in forms) form: printedReads(form.replaceAll('CALL', '$call --json'))};
      expect(asJson, {for (final form in forms) form: isEmpty}, reason: '$call --json');
    }
    expect(printedReads("'porelo agents\\n'\n'porelo vault list --json'"), ['porelo agents']);
    expect(printedReads('porelo agents \\\n  --json'), isEmpty);
    expect(printedReads('// sudo porelo agents\n# porelo \\\n'), isEmpty);
    expect(printedReads('sudo -n echo porelo agents'), isEmpty);
    expect(printedReads("say('the host runs '\n    'porelo agents');"), isEmpty);
  });

  // Harm: a step that reads a printed form passes the scan unseen, or one that reads JSON or calls no porelo fails it.
  test('options, line ends and comments are read as the shell and Dart read them', () {
    const cases = <String, List<String>>{
      'sudo -u porelo agents': [],
      'sudo -nu porelo agents': [],
      'sudo -uagent porelo agents': ['porelo agents'],
      'sudo --close-from 3 porelo agents': ['porelo agents'],
      'sudo --close-from=3 porelo agents': ['porelo agents'],
      'porelo ag\\\nents': ['porelo agents'],
      'porelo\\\nagents': [],
      'porelo agents --js\\\non': [],
      "run('sudo porelo '\n    // why\n    'agents');": ['porelo agents'],
      "run('sudo porelo agents '\n    // why\n    '--json');": [],
    };
    expect({for (final text in cases.keys) text: printedReads(text)}, cases);
  });

  // Harm: one long line holds the whole run of the repository's checks for good.
  test('a line of many options ends', () {
    expect(printedReads('sudo ${'-u ' * 2001}echo'), isEmpty);
    expect(printedReads('sudo ${'-u ' * 2000}porelo agents'), ['porelo agents']);
  });

  test('a call split over lines is named by its first line', () {
    expect(readsByLine('echo one\nsudo porelo \\\n  agents\nporelo vault list'), [
      (line: 2, read: 'porelo agents'),
      (line: 4, read: 'porelo vault list'),
    ]);
  });

  test('every integration step reads a porelo listing or task status as JSON', () {
    final found = <String>[
      for (final file in steps)
        for (final (:line, :read) in readsByLine(file.readAsStringSync())) '${file.path}:$line: $read',
    ];
    expect(found, isEmpty, reason: 'read by their printed text instead of --json:\n${found.join('\n')}');
  });
}

/// The commands whose answers a program reads by `--json` alone.
const _read =
    r'task\s+list|task\s+status|project\s+default\s+list|project\s+list|agents|talk\s+held|vault\s+list|'
    r'credentials\s+list';

/// One word of a command line, quoted in whole or in part, and the gap after it.
final _word = RegExp(r"""((?:"[^"]*"|'[^']*'|\\.|[^\s;|&"'\\])+)[^\S\n]+""");

/// A variable set for the command after it.
final _variable = RegExp(r'[A-Za-z_]\w*=');

/// The programs that run the command after them, with their short and long options that take the next word.
const _runners = <String, (String, Set<String>)>{
  'sudo': (
    'acCDghpRrtTuU',
    {
      '--auth-type', '--login-class', '--close-from', '--chdir', '--group', '--host', '--prompt', '--chroot', //
      '--role', '--type', '--command-timeout', '--user', '--other-user',
    },
  ),
  'env': ('aCSu', {'--argv0', '--chdir', '--split-string', '--unset'}),
  'xargs': (
    'adEILnPs',
    {'--arg-file', '--delimiter', '--max-args', '--max-procs', '--max-chars', '--process-slot-var'},
  ),
  'ssh': ('BbcDEeFIiJLlmOoPpQRSWw', {}),
};

/// Where a command starts: at the start of a line or a string, or after a shell separator.
final _start = RegExp('(?:[;|&({`\'"]|\\bthen|\\belse|\\bdo|\\bif|\\bwhile|\\buntil|!|^)\\s*', multiLine: true);

/// A call of one of them, with the rest of its command.
final _call = RegExp('(porelo\\s+(?:$_read))(?![\\w-])([^;|&\\n]*)');

/// Where the command that starts at [at] in [line] calls its own program: past the variables set for it and the
/// programs that run it. It goes word by word and never back, so that many options take no longer than reading them.
int _pastThePrefix(String line, int at) {
  Match? word() => _word.matchAsPrefix(line, at);
  for (var next = word(); next != null; next = word()) {
    final runner = _runners[next[1]];
    if (runner == null && _variable.matchAsPrefix(next[1]!) == null) return at;
    at = next.end;
    if (runner == null) continue;
    final (letters, names) = runner;
    for (var option = word(); option != null && option[1]!.startsWith('-'); option = word()) {
      at = option.end;
      final said = option[1]!;
      if (said == '--') break;
      // Of letters written together, the first that takes a word takes the rest, or the next word where none is left.
      final takes = said.startsWith('--')
          ? names.contains(said)
          : said.indexOf(RegExp('[$letters]')) == said.length - 1;
      if (takes) at = word()?.end ?? at;
    }
    if (next[1] != 'ssh') continue;
    at = word()?.end ?? at;
    if (word() case final end? when end[1] == '--') at = end.end;
  }
  return at;
}

/// A line that is a comment, in Dart or in the shell.
final _comment = RegExp(r'^\s*(//|#)');

/// A line that Dart passes over between two strings that follow each other.
final _between = RegExp(r'^\s*(//.*)?$');

/// The lines of [text], each with its number, where those a closing backslash or Dart strings following each other
/// join are one, under the number of the first.
List<(int, String)> _joined(String text) {
  final joined = <(int, String)>[];
  final lines = text.split('\n');
  for (var at = 0; at < lines.length; at++) {
    final first = at + 1;
    var line = lines[at];
    while (at + 1 < lines.length && !_comment.hasMatch(line)) {
      if (line.endsWith(r'\')) {
        line = '${line.replaceFirst(RegExp(r'\\+$'), '')}${lines[++at]}';
        continue;
      }
      var after = at + 1;
      while (after < lines.length - 1 && _between.hasMatch(lines[after])) {
        after++;
      }
      final next = lines[after];
      final string = RegExp('^\\s*r?[\'"]').matchAsPrefix(next);
      if (string != null && RegExp('[\'"]\\s*\$').hasMatch(line)) {
        final before = line.trimRight();
        // What ends with a line break ends its command: the next string starts a new one.
        line =
            '${before.substring(0, before.length - 1).replaceFirst(RegExp(r'\\n$'), '\n')}${next.substring(string.end)}';
      } else {
        break;
      }
      at = after;
    }
    joined.add((first, line));
  }
  return joined;
}

/// Each call in [text] of a listed porelo command without `--json`, with the number of the line it starts on, but
/// `porelo task list --watch`, which is the person's own view and is tested as what a person sees. A comment is no
/// call.
List<({int line, String read})> readsByLine(String text) => [
  for (final (number, line) in _joined(text))
    if (!_comment.hasMatch(line))
      // A set, since a quote inside a prefix starts at the same call again.
      for (final at in {for (final start in _start.allMatches(line)) _pastThePrefix(line, start.end)})
        if (_call.matchAsPrefix(line, at) case final call?
            when !call.group(2)!.contains('--json') &&
                !(call.group(1)!.startsWith(RegExp(r'porelo\s+task\s+list')) && call.group(2)!.contains('--watch')))
          (line: number, read: call.group(1)!.replaceAll(RegExp(r'\s+'), ' ')),
];

/// The calls [readsByLine] finds, without their lines.
List<String> printedReads(String text) => [for (final found in readsByLine(text)) found.read];
