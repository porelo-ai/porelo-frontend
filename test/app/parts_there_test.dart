@TestOn('linux')
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/machine_setup.dart' show MachineSetupFailed;
import 'package:porelo_frontend/src/app/parts_there.dart';
import 'package:porelo_frontend/src/app/root_there.dart';
import 'package:porelo_host/porelo_host.dart' show PlannedStep, Step, StepState;

/// What a machine gets besides Porelo, with programs that stand in for the machine's.
void main() {
  final asked = <String>[];
  final said = <String>[];
  setUp(() {
    asked.clear();
    said.clear();
  });

  void say({String? now, String? line}) {
    if (now != null) said.add('now $now');
    if (line != null) said.add(line);
  }

  /// A machine on which a command that holds a key of [answers] prints that, line by line.
  RootThere there(Map<String, List<Object>> answers, {ToRoot toRoot = ToRoot.isRoot}) => RootThere(
    toRoot: toRoot,
    password: () => 'marker',
    start: (command) {
      asked.add(command.join(' '));
      final printed = answers.entries.where((each) => command.last.contains(each.key)).firstOrNull?.value ?? const [];
      return Process.start('sh', [
        '-c',
        r'cat > /dev/null; printf "%s\n" "$@"',
        'stand-in',
        for (final line in printed) line is String ? line : jsonEncode({'v': 1, ...(line as Map<String, Object?>)}),
      ]);
    },
  );

  final plan = {
    'state': 'plan',
    'steps': [
      {'task': 'a', 'text': 'Start the homeserver', 'seconds': 5, 'when': false, 'part': 'matrix'},
    ],
  };

  test('the entry is started for its person in the background, and followed as the login', () async {
    final machine = there({
      '--detach': [
        {'state': 'run', 'run': 'r-1'},
      ],
      'follow': [
        plan,
        {'state': 'started', 'task': 'a'},
        {'state': 'end', 'exit': 0},
      ],
    });
    await partsByTheEntry(machine, ['matrix'], person: 'rowan')(say);
    expect(asked.first, endsWith(' --detach install matrix --person rowan'));
    expect(asked.last, endsWith(' follow r-1'));
    expect(said, ['now Start the homeserver', 'Start the homeserver']);
  });

  // Harm: a person reads that something was installed which the machine left out.
  test('a step the machine skips is not in the output', () async {
    final machine = there({
      '--detach': [
        {'state': 'run', 'run': 'r-1'},
      ],
      'follow': [
        {
          'state': 'plan',
          'steps': [
            for (final (task, text) in [('a', 'Start the homeserver'), ('b', 'Installing gVisor')])
              {'task': task, 'text': text, 'seconds': 5, 'when': true, 'part': 'matrix'},
          ],
        },
        {'state': 'started', 'task': 'a'},
        {'state': 'ok', 'task': 'a'},
        {'state': 'started', 'task': 'b'},
        {'state': 'skipped', 'task': 'b'},
        {'state': 'end', 'exit': 0},
      ],
    });
    await partsByTheEntry(machine, ['matrix'], person: 'rowan')(say);
    expect(said, [
      'now Start the homeserver',
      'Start the homeserver',
      'now Installing gVisor',
      'now Start the homeserver',
    ]);
  });

  test('a server’s setup leaves a skipped step out as well, and says once why it stopped', () {
    final steps = SetupSteps(say);
    const [
      Step('plan', StepState.plan, steps: [PlannedStep('b', 'Installing gVisor', seconds: 5)]),
      Step('a', StepState.started, text: 'Installing Porelo'),
      Step('a', StepState.done),
      Step('b', StepState.started),
      Step('b', StepState.done, skipped: true),
      Step('c', StepState.started, text: 'Making the folders'),
      Step('c', StepState.refused, words: 'no such directory', fix: 'no such directory'),
    ].forEach(steps.take);
    expect(said.where((each) => !each.startsWith('now ')), [
      'Installing Porelo',
      'Making the folders',
      'no such directory',
    ]);
    expect(steps.why, 'no such directory');
  });

  // Harm: a machine is called ready though its chat or its forge was never installed.
  for (final (what, lines, why) in [
    (
      'a step that failed',
      [
        {'state': 'failed', 'task': 'a', 'msg': 'no room on the disk'},
        {'state': 'end', 'exit': 1},
      ],
      'no room on the disk',
    ),
    ('a connection that broke', <Map<String, Object?>>[], 'connection to the machine was lost'),
    (
      'a machine that started again',
      [
        {'state': 'lost'},
      ],
      'started again',
    ),
  ]) {
    test('$what is said and nothing passes for installed', () async {
      final machine = there({
        '--detach': [
          {'state': 'run', 'run': 'r-1'},
        ],
        'follow': lines,
      });
      await expectLater(
        partsByTheEntry(machine, ['matrix'], person: 'rowan')(say),
        throwsA(isA<MachineSetupFailed>().having((failed) => failed.message, 'message', contains(why))),
      );
    });
  }

  final named = {
    '--detach': [
      {'state': 'run', 'run': 'r-1'},
    ],
  };
  List<String> starts() => asked.where((each) => each.contains('--detach')).toList();

  // Harm: a second installation of the same parts is started while the first goes on.
  test('after a lost connection the same run is followed, in this window and in one opened anew', () async {
    final answers = <String, List<Object>>{...named, 'follow': []};
    final kept = <String?>[];
    final install = partsByTheEntry(
      there(answers),
      ['matrix'],
      person: 'rowan',
      remember: (run) async => kept.add(run),
    );
    await expectLater(install(say), throwsA(isA<MachineSetupFailed>()));
    expect(kept, ['r-1']);
    answers['follow'] = [
      {'state': 'run', 'run': 'r-1'},
      {'state': 'end', 'exit': 0},
    ];
    await install(say);
    expect(starts(), hasLength(1));

    asked.clear();
    await partsByTheEntry(there(answers), ['matrix'], person: 'rowan', run: 'r-1')(say);
    expect(starts(), isEmpty);
    expect(asked.single, endsWith(' follow r-1'));
  });

  // Harm: parts that failed can never be tried again, since the run that ended is followed for ever.
  for (final (what, lines) in <(String, List<Object>)>[
    (
      'that ended badly',
      [
        {'state': 'run', 'run': 'r-1'},
        {'state': 'end', 'exit': 1},
      ],
    ),
    (
      'the machine does not know',
      [
        {'state': 'failed', 'task': 'entry', 'msg': 'No run named r-1'},
      ],
    ),
  ]) {
    test('after a run $what another one is started', () async {
      final kept = <String?>[];
      final answers = <String, List<Object>>{...named, 'follow': lines};
      final install = partsByTheEntry(
        there(answers),
        ['matrix'],
        person: 'rowan',
        run: 'r-1',
        remember: (run) async => kept.add(run),
      );
      await expectLater(install(say), throwsA(isA<MachineSetupFailed>()));
      expect(starts(), isEmpty);
      expect(kept, [null]);
      answers['follow'] = [
        {'state': 'end', 'exit': 0},
      ];
      await install(say);
      expect(starts(), hasLength(1));
    });
  }

  test('an entry that refuses names its reason, and nothing is followed', () async {
    final machine = there({
      '--detach': [
        {'state': 'refused', 'msg': 'not root'},
      ],
    });
    await expectLater(
      partsByTheEntry(machine, ['matrix'], person: 'rowan')(say),
      throwsA(isA<MachineSetupFailed>().having((failed) => failed.message, 'message', contains('not root'))),
    );
    expect(asked, hasLength(1));
  });

  // Harm: a server gets VMs for its builds with no forge to run them or no way to start one.
  test('VMs in builds bring the forge and KVM, each once', () {
    expect(featuresWith(['vm-pool']), {'vm-pool', 'forge', 'kvm'});
    expect(featuresWith(['forge', 'vm-pool']), hasLength(3));
    expect(featuresWith(['forge', 'gvisor']), {'forge', 'gvisor'});
  });
}
