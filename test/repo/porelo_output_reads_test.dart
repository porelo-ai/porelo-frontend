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

  test('every integration step reads a porelo listing or task status as JSON', () {
    final found = <String>[
      for (final file in steps)
        for (final (index, line) in file.readAsLinesSync().indexed)
          for (final read in printedReads(line)) '${file.path}:${index + 1}: $read',
    ];
    expect(found, isEmpty, reason: 'read by their printed text instead of --json:\n${found.join('\n')}');
  });
}

/// The commands whose answers a program reads by `--json` alone.
const _read =
    r'task\s+list|task\s+status|project\s+default\s+list|project\s+list|agents|talk\s+held|vault\s+list|'
    r'credentials\s+list';

/// A call of one of them where a command starts: at the start of a line or a string, or after a shell separator.
final _call = RegExp(
  '(?:^|[;|&({`\'"]|\\bthen|\\belse|\\bdo|\\bif|\\bwhile|\\buntil|!)\\s*(porelo\\s+(?:$_read))(?![\\w-])([^;|&\\n]*)',
  multiLine: true,
);

/// Each call in [text] of a listed porelo command without `--json`, but `porelo task list --watch`, which is the
/// person's own view and is tested as what a person sees. A comment is no call.
List<String> printedReads(String text) => <String>[
  for (final line in text.split('\n'))
    if (!RegExp(r'^\s*(//|#)').hasMatch(line))
      for (final call in _call.allMatches(line))
        if (!call.group(2)!.contains('--json') &&
            !(call.group(1)!.startsWith(RegExp(r'porelo\s+task\s+list')) && call.group(2)!.contains('--watch')))
          call.group(1)!.replaceAll(RegExp(r'\s+'), ' '),
];
