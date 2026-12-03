import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/block_host.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/operations.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';

import '../features/support/world.dart';

/// A machine that keeps every member of what it is asked to start, and answers what a test sets.
class _Machine extends FakeBackend {
  _Machine(super.tasks);

  final asked = <Map<String, Object?>>[];
  List<StartEvent> says = const [];
  Object? fails;
  StartProgress answer = const StartProgress(container: 'p-made', exitCode: 0, action: StartAction.create);
  TaskResult? handed;

  Future<StartProgress> _start(Map<String, Object?> order, void Function(StartEvent event)? onEvent) async {
    asked.add(order);
    says.forEach(onEvent ?? (_) {});
    if (fails case final failure?) throw failure;
    return answer;
  }

  static Map<String, Object?> _members(StartParts parts) => {
    'rights': parts.rights,
    'projectServices': parts.projectServices,
    'readOnly': parts.readOnly,
    'allRepositories': parts.allRepositories,
    'noGate': parts.noGate,
    'place': parts.place,
    'readLanded': parts.readLanded,
    'writeAs': parts.writeAs,
  };

  @override
  Future<StartProgress> startOrdered({
    required String project,
    required String repository,
    required String agent,
    required String model,
    required Mode mode,
    required String prompt,
    required StartParts parts,
    String? callerKey,
    void Function(StartEvent event)? onEvent,
    String? result,
    Map<String, String> given = const {},
    TrackedWork? work,
    String? task,
  }) => _start({
    'project': project,
    'repository': repository,
    'agent': agent,
    'model': model,
    'mode': mode.name,
    'prompt': prompt,
    'callerKey': callerKey,
    'result': result,
    'given': given,
    'work': work,
    'task': task,
    'parts': _members(parts),
  }, onEvent);

  @override
  Future<StartProgress> startDiscussion({
    required String project,
    required String agent,
    required String model,
    required Mode mode,
    required String prompt,
    required StartParts parts,
    String? callerKey,
    void Function(StartEvent event)? onEvent,
  }) => _start({
    'project': project,
    'agent': agent,
    'model': model,
    'mode': mode.name,
    'prompt': prompt,
    'callerKey': callerKey,
    'parts': _members(parts),
  }, onEvent);

  @override
  Future<AgentsOnTheMachine> agentsOn() async => (
    agents: const <Agent>[
      Agent(name: 'claude', label: 'Claude Code', binary: '', version: '', from: '', allowedDomains: <String>[]),
    ],
    failures: const <String, String>{},
    shadowed: const <ShadowedAgent>[],
  );

  @override
  Future<TaskResult> taskResult(String task) async => handed!;
}

class _Frame implements BlockFrame {
  _Frame(this.operations);

  @override
  final Operations operations;

  final opened = <String>[];
  final signIns = <String>[];
  bool offers = true;

  @override
  void openOperation(String id) => opened.add(id);

  @override
  bool offerSignIn(Machine machine, FleetBackend backend, String agent, String label) {
    signIns.add('${machine.name}/$agent/$label');
    return offers;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Map<String, dynamic> _row(String container, [Map<String, dynamic> more = const {}]) => {
  'name': container,
  'task': container,
  'project': 'p',
  'running': true,
  ...more,
};

const _order = BlockStartOrder(
  project: 'p',
  repository: 'r',
  agent: 'claude',
  model: 'm',
  mode: 'AGENT',
  prompt: 'do',
  parts: {
    'rights': <String>['push'],
    'projectServices': false,
  },
  title: 'Start it',
  pressed: true,
  callerKey: 'k',
);

Future<BlockRefusal> _refused(Future<Object?> asked) async {
  try {
    await asked;
  } on BlockRefusal catch (refusal) {
    return refusal;
  }
  fail('It was not refused.');
}

void main() {
  late _Machine machine;
  late Operations operations;
  late _Frame frame;
  late WindowBlockHost host;
  late String on;

  Future<void> open(List<Task> tasks) async {
    machine = _Machine(tasks);
    final served = machine;
    addTearDown(served.stop);
    final settings = Settings(MemorySettingsStore());
    final machines = Machines(settings, reach: (_) => served, tunnels: FakeTunnels());
    await machines.load();
    operations = Operations(saveDelay: Duration.zero);
    final running = operations;
    addTearDown(running.dispose);
    host = WindowBlockHost('b', machines: machines, shell: ShellModel(), settings: settings);
    frame = _Frame(operations);
    host.frame = frame;
    addTearDown(machines.dispose);
    addTearDown(host.dispose);
    await pumpEventQueue();
    on = machines.current.name;
  }

  setUp(() => open([Task.from(_row('p-mine'))]));

  // Harm: the planner is told an end, an outcome or a landing the machine never gave, or none, and work that ended
  // stands as running for good.
  test('a task is told with its end, its outcome and where its work landed, as the machine gave them', () async {
    await open([
      Task.from(
        _row('p-ended', {
          'running': false,
          'run': 'run-7',
          'repository': 'r',
          'callerKey': 'offer-1',
          'rights': ['reply'],
          'agentEnded': {
            'at': '2026-11-12T14:10:05Z',
            'finished': true,
            'error': 'out of credit',
            'answer': 'Findings:',
            'unpushed': 3,
          },
          'ended': {'outcome': 'BLOCKED', 'why': 'needs a key', 'at': '2026-11-12T14:11:00Z'},
          'landed': [
            {'branch': 'main', 'ref': 'refs/heads/main', 'remote': 'https://forge.example/r.git', 'commit': 'c0ffee'},
            {'branch': 'other', 'commit': 7},
          ],
        }),
      ),
      Task.from(
        _row('p-runs', {
          'rights': ['push'],
        }),
      ),
      Task.from(_row('p-older', {'landed': <Object>[]})),
    ]);
    for (final rows in [host.tasks(on).value!, await host.readTasks(on)]) {
      final [ended, runs, older] = rows;
      expect(
        (ended.task.name, ended.running, ended.run, ended.repository, ended.callerKey, ended.mayPush),
        ('p-ended', false, 'run-7', 'r', 'offer-1', false),
      );
      final end = ended.agentEnd!;
      expect(
        (end.at, end.finished, end.error, end.lastAnswer, end.unpushed),
        ('2026-11-12T14:10:05Z', true, 'out of credit', 'Findings:', 3),
      );
      expect(
        (ended.outcome!.outcome, ended.outcome!.why, ended.outcome!.at),
        ('BLOCKED', 'needs a key', '2026-11-12T14:11:00Z'),
      );
      expect(
        [for (final each in ended.landed!) (each.branch, each.ref, each.remote, each.commit)],
        [('main', 'refs/heads/main', 'https://forge.example/r.git', 'c0ffee'), ('other', '', '', '')],
      );
      expect((runs.running, runs.agentEnd, runs.outcome, runs.landed, runs.mayPush), (true, null, null, null, true));
      expect(older.landed, isEmpty, reason: 'landed nowhere is not unknown');
      expect(older.mayPush, isNull);
    }
  });

  // Harm: a task starts with arguments its order did not name, or with rights, a place or an account left out.
  test('a start reaches the machine with every member of its order', () async {
    await host.startTask(
      on,
      const BlockStartOrder(
        project: 'p',
        repository: 'r',
        task: 'r-reviewer',
        agent: 'codex',
        model: 'model-one',
        mode: 'UNATTENDED',
        prompt: '  Work on r.\n',
        parts: {
          'rights': <String>['reply', 'openThreads'],
          'projectServices': true,
          'readOnly': true,
          'noGate': true,
          'place': <String, Object?>{
            'gatePush': {'name': 'fix'},
          },
          'readLanded': <String>['p-author'],
          'writeAs': 'review',
        },
        title: 'Start it',
        pressed: false,
        callerKey: 'offer-1',
        result: 'analysis.json',
        given: {'issue.md': 'text'},
        work: (issue: 'acme/shop#7', phase: 'Implementing'),
      ),
    );
    expect(machine.asked.single, {
      'project': 'p',
      'repository': 'r',
      'agent': 'codex',
      'model': 'model-one',
      'mode': 'UNATTENDED',
      'prompt': '  Work on r.\n',
      'callerKey': 'offer-1',
      'result': 'analysis.json',
      'given': {'issue.md': 'text'},
      'work': (issue: 'acme/shop#7', phase: 'Implementing'),
      'task': 'r-reviewer',
      'parts': {
        'rights': ['reply', 'openThreads'],
        'projectServices': true,
        'readOnly': true,
        'allRepositories': false,
        'noGate': true,
        'place': {
          'gatePush': {'name': 'fix'},
        },
        'readLanded': ['p-author'],
        'writeAs': 'review',
      },
    });
  });

  // Harm: a discussion starts with an agent the person never chose, or as a task that may write.
  test('a start in no repository reaches the machine with its agent, its key and what it may read', () async {
    machine.answer = const StartProgress(container: 'p-discussion', exitCode: 0, action: StartAction.create);
    await host.startTask(
      on,
      const BlockStartOrder(
        project: 'p',
        agent: 'pi',
        model: 'model-two',
        mode: 'AGENT',
        prompt: 'Discuss.',
        parts: {'rights': <String>[], 'projectServices': false, 'readOnly': true, 'allRepositories': true},
        title: 'Discuss it',
        pressed: false,
        callerKey: 'offer-2',
      ),
    );
    expect(machine.asked.single, {
      'project': 'p',
      'agent': 'pi',
      'model': 'model-two',
      'mode': 'AGENT',
      'prompt': 'Discuss.',
      'callerKey': 'offer-2',
      'parts': {
        'rights': <String>[],
        'projectServices': false,
        'readOnly': true,
        'allRepositories': true,
        'noGate': false,
        'place': null,
        'readLanded': <String>[],
        'writeAs': null,
      },
    });
  });

  // Harm: a refused start, or one that made its container and then failed, reads as a started task, and its reason is
  // lost.
  test('a start that answers no standing task is refused in the words it printed', () async {
    for (final (answer, words) in const [
      (
        StartProgress(
          container: 'p-mine',
          exitCode: 1,
          action: StartAction.running,
          output: ['porelo: the task p-mine is already running'],
        ),
        'porelo: the task p-mine is already running',
      ),
      (
        StartProgress(
          container: 'p-made',
          exitCode: 70,
          action: StartAction.create,
          output: ['porelo: the agent could not be started'],
        ),
        'porelo: the agent could not be started',
      ),
    ]) {
      machine.answer = answer;
      final refused = await _refused(host.startTask(on, _order));
      expect((refused.name, refused.words, refused.byMachine), ('StartRefused', words, false));
      await pumpEventQueue();
      final operation = operations.all.last;
      expect((operation.running, operation.failed), (false, true));
      expect(operation.summary, contains(words));
    }
  });

  group('what Start says runs as an operation of the window', () {
    const step = StartStep(step: 'IMAGE', state: 'RUNNING', text: 'Building the image', waitingOn: '', cause: '');

    // Harm: a person who pressed Start sees nothing while the machine prepares, and presses again or waits blind.
    test('a pressed start shows its steps and lines on its machine, done once the task stands', () async {
      machine.says = const [step, StartLine('image built')];
      await host.startTask(on, _order);
      await pumpEventQueue();
      final operation = operations.all.single;
      expect(frame.opened, [operation.id]);
      expect(operation.machine, on);
      expect(operation.steps['IMAGE']?.text, 'Building the image');
      expect(operation.output, ['image built']);
      expect(operation.state, OperationState.succeeded);
      expect(machine.asked, hasLength(1));
    });

    // Harm: a refused start reads as done, or says no reason where the person waits for it.
    test('a start refused after it said something fails in the words of the refusal', () async {
      machine
        ..says = const [step]
        ..fails = const VarlinkException('org.fuin.porelo.Tasks1.SignInNeeded', {'agent': 'claude'});
      await _refused(host.startTask(on, _order));
      await pumpEventQueue();
      final operation = operations.all.single;
      expect((operation.running, operation.failed), (false, true));
      expect(operation.summary, startsWith('Claude Code is not signed in on $on'));
    });

    // Harm: a fault of the window's own while Start answers leaves its operation running for ever.
    test('a start that breaks in the window ends as failed', () async {
      machine
        ..says = const [step]
        ..fails = StateError('the window broke');
      await expectLater(host.startTask(on, _order), throwsStateError);
      await pumpEventQueue();
      final operation = operations.all.single;
      expect((operation.running, operation.failed), (false, true));
      expect(operation.summary, contains('the window broke'));
    });
  });

  // Harm: a person is told Needs you offers a sign-in that it does not offer, or under a name they do not know.
  test('a sign-in is said to be offered only where the window offers it, under the name of the agent', () async {
    machine.fails = const VarlinkException('org.fuin.porelo.Tasks1.SignInNeeded', {'agent': 'claude'});
    frame.offers = false;
    final not = await _refused(host.startTask(on, _order));
    expect(not.words, contains('Claude Code is not signed in on $on'));
    expect(not.words, isNot(contains('Needs you')));
    expect(not.parameters['label'], 'Claude Code');
    frame.offers = true;
    final offered = await _refused(host.startTask(on, _order));
    expect(offered.words, endsWith('Needs you offers its sign-in.'));
    expect(frame.signIns, ['$on/claude/Claude Code', '$on/claude/Claude Code']);
  });

  // Harm: a result the machine would not take, or that is missing, is told as another state, and its stage waits for
  // ever or is taken as handed.
  test('a result is told in the state the machine gave it', () async {
    const task = 'p-mine';
    for (final (state, told) in [
      (ResultState.handed, 'handed'),
      (ResultState.missing, 'missing'),
      (ResultState.tooLarge, 'too-large'),
      (ResultState.unreadable, 'unreadable'),
      (ResultState.unknown, 'unknown'),
    ]) {
      machine.handed = TaskResult(name: 'analysis.json', state: state);
      final result = await host.taskResult(BlockTask(machine: on, project: 'p', name: task));
      expect((result.name, result.state, result.content), ('analysis.json', told, null));
    }
  });
}
