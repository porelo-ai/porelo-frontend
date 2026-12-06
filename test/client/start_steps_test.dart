@Tags(<String>['linux'])
library;

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';
import 'package:porelo_mock/machine.dart';
import 'package:porelo_mock/mock_daemon.dart';

void main() {
  late MockDaemon daemon;

  setUp(() async {
    daemon = MockDaemon();
    await daemon.start();
  });
  tearDown(() => daemon.stop());

  Future<PoreloClient> connect() => PoreloClient.connect(Backend(socketPath: daemon.socketPath, label: 'mock'));

  // Harm: an older daemon can refuse or misread every start if sent an unknown parameter.
  for (final declaration in <({String? description, bool steps})>[
    (description: null, steps: false),
    (description: 'method Start(task: ?string) -> (steps: ?[]StartStep)', steps: false),
    (description: '# method Start(steps: ?bool)\nmethod Start(task: ?string) -> ()', steps: false),
    (description: 'method Start(task: ?string, footsteps: ?bool) -> ()', steps: false),
    (description: 'method Other(steps: ?bool) -> ()\nmethod Start(task: ?string) -> ()', steps: false),
    (description: 'method Start(options: (steps: ?bool)) -> ()', steps: false),
    (description: 'method Start(\n task: ?string,\n steps: ?bool\n) -> (exitCode: ?int)', steps: true),
  ]) {
    test('Start requests steps only from its declared inputs: ${declaration.description}', () async {
      daemon.description = declaration.description;
      Map<String, dynamic>? asked;
      daemon.stream('Start', (parameters) async* {
        asked = parameters;
        yield <String, dynamic>{'exitCode': 0};
      });
      await (await connect()).start(task: 'work').toList();
      expect(
        asked,
        declaration.steps ? <String, dynamic>{'task': 'work', 'steps': true} : <String, dynamic>{'task': 'work'},
      );
    });
  }

  // Harm: an older daemon refuses a start that names an input it does not have.
  for (final declaration in <({String description, bool from})>[
    (description: 'method Start(task: ?string) -> ()', from: false),
    (description: '# from: ?string\nmethod Start(task: ?string) -> ()', from: false),
    (description: 'method Start(task: ?string, from: ?string) -> ()', from: true),
  ]) {
    test('Start names a checkout\'s branch only to one that declares it: ${declaration.description}', () async {
      daemon.description = declaration.description;
      Map<String, dynamic>? asked;
      daemon.stream('Start', (parameters) async* {
        asked = parameters;
        yield <String, dynamic>{'exitCode': 0};
      });
      await (await connect()).start(task: 'work', from: 'feature/x').toList();
      expect(asked, <String, dynamic>{'task': 'work', if (declaration.from) 'from': 'feature/x'});
    });
  }

  // Harm: the cause a start ended for is on the wire and never reaches the window.
  test('the final reply carries the cause of a start that ended without its task', () async {
    daemon.stream('Start', (_) async* {
      yield <String, dynamic>{'line': 'refusing'};
      yield <String, dynamic>{'exitCode': 69, 'reason': 'vault_locked'};
    });
    final replies = await (await connect()).start(task: 'work').toList();
    expect(replies.last.reason, 'vault_locked');
    expect(replies.first.reason, isNull);
  });

  test('a final reply without a cause has none', () async {
    daemon.stream('Start', (_) async* {
      yield <String, dynamic>{'exitCode': 70, 'reason': ''};
    });
    expect((await (await connect()).start(task: 'work').toList()).last.reason, isNull);
  });

  test('the stream path throws the failure with the cause the final reply named', () async {
    daemon.stream('Start', (_) async* {
      yield <String, dynamic>{'exitCode': 69, 'reason': 'vault_locked'};
    });
    final backend = PoreloBackend(Backend(socketPath: daemon.socketPath, label: 'mock'));
    await backend.open();
    await expectLater(
      backend.startTask().toList(),
      throwsA(isA<OperationFailed>().having((failed) => failed.reason, 'reason', 'vault_locked')),
    );
  });

  test('Start names no branch where none was given', () async {
    daemon.description = 'method Start(task: ?string, from: ?string) -> ()';
    Map<String, dynamic>? asked;
    daemon.stream('Start', (parameters) async* {
      asked = parameters;
      yield <String, dynamic>{'exitCode': 0};
    });
    await (await connect()).start(task: 'work').toList();
    expect(asked, <String, dynamic>{'task': 'work'});
  });

  // Harm: work that started from another branch than the person's reads as having started from theirs.
  for (final settled in <({String? source, String? sent, String words})>[
    (source: 'FROM', sent: 'feature/x', words: 'the branch your checkout on this computer is on'),
    (source: 'FROM', sent: null, words: 'the branch named for it'),
    (source: 'PROJECT', sent: null, words: 'the base branch the project\u2019s file names'),
    (source: 'DEFAULT', sent: null, words: 'the repository\u2019s default branch'),
    (source: 'LATER', sent: null, words: 'The work starts from feature/x.'),
  ]) {
    test('a start says which branch it started from and why: ${settled.source}, sent ${settled.sent}', () async {
      daemon.description = 'method Start(task: ?string, from: ?string) -> ()';
      daemon.stream('Start', (_) async* {
        yield <String, dynamic>{'exitCode': 0, 'baseBranch': 'feature/x', 'baseSource': settled.source};
      });
      final backend = PoreloBackend(Backend(socketPath: daemon.socketPath, label: 'mock'));
      await backend.open();
      final lines = await backend
          .startTask(task: 'work', from: settled.sent)
          .where((event) => event is StartLine)
          .map((event) => (event as StartLine).line)
          .toList();
      expect(lines.single, startsWith('The work starts from feature/x'));
      expect(lines.single, contains(settled.words));
    });
  }

  // Harm: a start that failed or was refused reads as work that started from a branch.
  for (final stopped in <({String name, Map<String, dynamic> reply})>[
    (name: 'a failed start', reply: {'exitCode': 70, 'baseBranch': 'feature/x', 'baseSource': 'FROM'}),
    (
      name: 'a refused start',
      reply: {'exitCode': 0, 'action': 'RUNNING', 'baseBranch': 'feature/x', 'baseSource': 'FROM'},
    ),
  ]) {
    test('${stopped.name} says no branch it started from', () async {
      daemon.description = 'method Start(task: ?string, from: ?string) -> ()';
      daemon.stream('Start', (_) async* {
        yield stopped.reply;
      });
      final backend = PoreloBackend(Backend(socketPath: daemon.socketPath, label: 'mock'));
      await backend.open();
      final lines = <String>[];
      try {
        await for (final event in backend.startTask(task: 'work', from: 'feature/x')) {
          if (event is StartLine) lines.add(event.line);
        }
      } on Exception {
        // The failure is said by the operation; only what came before it is read here.
      }
      expect(lines.where((line) => line.contains('starts from')), isEmpty);
    });
  }

  // Harm: work that goes on reads as started anew, from a branch "named for it" nobody named now.
  test('resumed work says it goes on from the branch it started from', () async {
    daemon.description = 'method Start(task: ?string, from: ?string) -> ()';
    daemon.stream('Start', (_) async* {
      yield <String, dynamic>{'exitCode': 0, 'action': 'RESUME', 'baseBranch': 'feature/x', 'baseSource': 'FROM'};
    });
    final backend = PoreloBackend(Backend(socketPath: daemon.socketPath, label: 'mock'));
    await backend.open();
    final lines = await backend
        .startTask(task: 'work')
        .where((event) => event is StartLine)
        .map((event) => (event as StartLine).line)
        .toList();
    expect(lines.single, 'The work goes on from feature/x, the branch it started from.');
  });

  // Harm: a task whose agent the machine ran again reads as a start that did not happen, so its planner offers it again.
  test('an agent run again in its container is a start that went through', () async {
    expect(const StartAction('RERUN').starts, isTrue);
    expect(const StartAction('RERUN').isKnown, isTrue);
    daemon.stream('Start', (_) async* {
      yield <String, dynamic>{'exitCode': 0, 'action': 'RERUN', 'baseBranch': 'feature/x', 'baseSource': 'FROM'};
    });
    final backend = PoreloBackend(Backend(socketPath: daemon.socketPath, label: 'mock'));
    await backend.open();
    final lines = await backend
        .startTask(task: 'work')
        .where((event) => event is StartLine)
        .map((event) => (event as StartLine).line)
        .toList();
    expect(lines.single, 'The work goes on from feature/x, the branch it started from.');
  });

  // Harm: a person who started work finds it under another name, with nothing saying why.
  group("a start that took another name says why, once, after the branch", () {
    const note = 'name my-first is held by the task my-first; this task is my-first-2';
    Future<List<String>> said(Map<String, dynamic> reply) async {
      daemon.stream('Start', (_) async* {
        yield <String, dynamic>{'line': 'starting', 'nameNote': 'not on a line that is no final reply'};
        yield reply;
      });
      final backend = PoreloBackend(Backend(socketPath: daemon.socketPath, label: 'mock'));
      await backend.open();
      final lines = <String>[];
      try {
        await for (final event in backend.startTask()) {
          if (event is StartLine) lines.add(event.line);
        }
      } on Exception {
        // The failure is said by the operation; only the lines are read here.
      }
      return lines;
    }

    test('a start that worked', () async {
      final lines = await said({'exitCode': 0, 'baseBranch': 'main', 'baseSource': 'DEFAULT', 'nameNote': note});
      expect(lines, hasLength(3));
      expect(lines[1], startsWith('The work starts from main'));
      expect(lines.last, note);
    });

    test('written out where it holds what could forge a line', () async {
      final forged = 'held${String.fromCharCode(0x0a)}fake line${String.fromCharCode(0x202e)}';
      final lines = await said({'exitCode': 0, 'nameNote': forged});
      expect(lines.last, r'held\nfake line\u{202e}');
    });

    test('a failed or refused start says none', () async {
      expect(await said({'exitCode': 70, 'nameNote': note}), ['starting']);
      expect(await said({'exitCode': 0, 'action': 'RUNNING', 'nameNote': note}), ['starting']);
    });

    test('a long one is cut', () async {
      expect((await said({'exitCode': 0, 'nameNote': 'x' * 400})).last, '${'x' * 300} … cut');
    });

    test('an empty note says none', () async {
      expect(await said({'exitCode': 0, 'nameNote': ''}), ['starting']);
    });
  });

  test('a machine that does not say the branch says nothing of it', () async {
    daemon.stream('Start', (_) async* {
      yield <String, dynamic>{'exitCode': 0};
    });
    final backend = PoreloBackend(Backend(socketPath: daemon.socketPath, label: 'mock'));
    await backend.open();
    expect(await backend.startTask(task: 'work').where((event) => event is StartLine).toList(), isEmpty);
  });

  // Harm: losing the failed dependency leaves a start looking as though it still waits.
  test('the waiting mock start delivers its failed dependency and ends with exit 69', () async {
    final machine = MockMachine(daemon, situation: 'start-waits', pace: Duration.zero);
    addTearDown(machine.close);
    final client = await connect();
    final waiting = Completer<void>();
    final progress = <StartProgress>[];
    final ended = client.start(project: 'checkout', task: 'new-work').forEach((reply) {
      progress.add(reply);
      if (reply.step?.state == 'WAITING') waiting.complete();
    });
    await waiting.future;
    expect(progress.last.step?.waitingOn, "the room's homeserver");
    expect(progress.any((reply) => reply.exitCode != null), isFalse);
    machine.failWaitingStart();
    await ended;
    final steps = progress.map((reply) => reply.step).whereType<StartStep>().toList();
    expect(steps.map((step) => step.step), <String>['SOURCE', 'CHECKS', 'CREDENTIALS', 'CONVERSATION', 'CONVERSATION']);
    expect(steps.map((step) => step.state), <String>['DONE', 'DONE', 'DONE', 'WAITING', 'FAILED']);
    expect(steps[3].waitingOn, "the room's homeserver");
    expect(steps.last.cause, 'Error: I/O error: Resource temporarily unavailable (os error 11)');
    expect(progress.last.exitCode, 69);
  });

  // Harm: dropping a final reply's steps hides the reason a repository refused to start.
  test('final steps and lines reach the backend consumer before the refusal', () async {
    daemon.description = 'method Start(steps: ?bool) -> ()';
    daemon.stream('Start', (_) async* {
      yield <String, dynamic>{
        'exitCode': 64,
        'output': <String>['Nothing was started.'],
        'steps': <Object?>[
          <String, dynamic>{
            'step': 'CHECKS',
            'state': 'FAILED',
            'text': 'Checking the repository',
            'waitingOn': '',
            'cause': 'porelo.yml belongs to the repository.',
          },
        ],
      };
    });
    final backend = PoreloBackend(Backend(socketPath: daemon.socketPath, label: 'mock'));
    await backend.open();
    final events = <StartEvent>[];
    await expectLater(backend.startTask(task: 'work').forEach(events.add), throwsA(isA<OperationFailed>()));
    expect(events.whereType<StartLine>().single.line, 'Nothing was started.');
    expect(events.whereType<StartStep>().single.cause, 'porelo.yml belongs to the repository.');
  });

  // Harm: a new step or state from a newer daemon must not crash a start.
  test('unknown values and extra fields survive the wire without casts', () async {
    daemon.stream('Start', (_) async* {
      yield <String, dynamic>{
        'step': <String, dynamic>{
          'step': 'FUTURE_STEP',
          'state': 'FUTURE_STATE',
          'text': 'Future work',
          'waitingOn': '',
          'cause': '',
          'future': true,
        },
      };
      yield <String, dynamic>{'exitCode': 0};
    });
    final step = (await (await connect()).start().first).step!;
    expect(step.step, 'FUTURE_STEP');
    expect(step.state, 'FUTURE_STATE');
    expect(step.text, 'Future work');
  });

  // Harm: malformed wire fields must not throw a cast error and strand the operation.
  test('every step field is checked before it is read', () {
    for (final field in <String>['step', 'state', 'text', 'waitingOn', 'cause']) {
      final map = <String, dynamic>{
        'step': 'CHECKS',
        'state': 'FAILED',
        'text': 'Checking',
        'waitingOn': '',
        'cause': '',
      };
      map[field] = <int>[1];
      final parsed = StartStep.from(map);
      expect(
        <String, String>{
          'step': parsed.step,
          'state': parsed.state,
          'text': parsed.text,
          'waitingOn': parsed.waitingOn,
          'cause': parsed.cause,
        }[field],
        '',
      );
    }
  });
}
