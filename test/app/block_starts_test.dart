import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_block/testing.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/block_host.dart';
import 'package:porelo_frontend/src/app/block_window.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/operations.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';

import '../features/support/world.dart';

Task _task(String container, {String project = 'p', String key = ''}) => Task.from({
  'name': container,
  'task': container.split('-').last,
  'project': project,
  'running': true,
  'callerKey': key,
});

/// A machine that starts what it is asked and keeps each order.
class _Machine extends FakeBackend {
  _Machine(super.tasks);

  final orders = <({String project, String? repository, String? key, StartParts parts, Map<String, String> given})>[];
  Object? fails;
  Object? refreshFails;
  bool unnamed = false;
  Object? stopFails;
  Object? listFails;
  Completer<void>? holding;
  List<StartEvent> says = const [];
  String outcome = 'STOPPED';
  TaskResult? handed;

  Future<StartProgress> _start(
    String project,
    String? repository,
    String? key,
    StartParts parts,
    Map<String, String> given,
    void Function(StartEvent event)? onEvent,
  ) async {
    orders.add((project: project, repository: repository, key: key, parts: parts, given: given));
    for (final event in says) {
      onEvent?.call(event);
    }
    await holding?.future;
    if (fails case final failure?) throw failure;
    if (unnamed) {
      if (key != null) bringsUp(_task('$project-made', project: project, key: key));
      return const StartProgress(exitCode: 0, action: StartAction.create);
    }
    bringsUp(_task('$project-made', project: project, key: key ?? ''));
    return StartProgress(container: '$project-made', exitCode: 0, action: StartAction.create);
  }

  @override
  Future<List<Task>> tasks() async {
    if (listFails case final failure?) throw failure;
    return super.tasks();
  }

  @override
  Future<List<Project>> projects() async {
    if (refreshFails case final failure?) throw failure;
    return super.projects();
  }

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
  }) => _start(project, repository, callerKey, parts, given, onEvent);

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
  }) => _start(project, null, callerKey, parts, const {}, onEvent);

  @override
  Future<Stopped> stopTask(String task) async {
    if (outcome != 'STOPPED') {
      return Stopped.from({'outcome': outcome, 'helpers': 0, 'surviving': <String>[], 'detail': 'held by the machine'});
    }
    // A push would have the window read the projects by itself, beside the stop.
    if (refreshFails != null) {
      stops.add(task);
      return Stopped.from(const {'outcome': 'STOPPED', 'helpers': 0, 'surviving': <String>[]});
    }
    return super.stopTask(task);
  }

  @override
  Future<TaskResult> taskResult(String task) async =>
      handed ?? (throw const VarlinkException('org.fuin.porelo.Tasks1.NoResult', {'detail': 'nothing handed back'}));
}

/// A machine that never answers.
class _Silent extends _Machine {
  _Silent(super.tasks);

  @override
  Future<ServiceInfo> open() => throw const VarlinkDisconnected('nothing there');
}

class _Frame implements BlockFrame {
  _Frame(this.operations);

  @override
  final Operations operations;

  final unlocks = <Completer<bool>>[];
  final handings = <(String, Completer<bool>)>[];

  @override
  Future<bool> unlockVaultHere() {
    unlocks.add(Completer());
    return unlocks.last.future;
  }

  @override
  Future<bool> handOnForgeTokenHere(String origin) {
    handings.add((origin, Completer()));
    return handings.last.$2.future;
  }

  final opened = <String>[];
  final signIns = <(String, String)>[];
  bool offerFails = false;

  @override
  void openOperation(String id) => opened.add(id);

  @override
  bool offerSignIn(Machine machine, FleetBackend backend, String agent, String label) {
    if (offerFails) throw StateError('no row');
    signIns.add((machine.name, agent));
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

BlockStartOrder _order({
  String? repository = 'r',
  String? key = 'k',
  bool pressed = false,
  Map<String, Object?> parts = const {
    'rights': <String>['push'],
    'projectServices': false,
  },
  Map<String, String> given = const {'issue.md': 'text'},
}) => BlockStartOrder(
  project: 'p',
  repository: repository,
  agent: 'a',
  model: 'm',
  mode: 'auto',
  prompt: 'do',
  parts: parts,
  title: 'Start it',
  pressed: pressed,
  callerKey: key,
  given: repository == null ? const {} : given,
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
  late _Machine here;
  late _Machine there;
  late Machines machines;
  late Operations operations;
  late _Frame frame;
  late WindowBlockHost host;
  late Machine second;

  setUp(() async {
    here = _Machine([_task('p-mine')]);
    there = _Machine([_task('p-mine'), _task('p-other')]);
    addTearDown(here.stop);
    addTearDown(there.stop);
    final settings = Settings(MemorySettingsStore());
    second = const Machine(name: 'there', socketPath: '/nowhere/there.sock');
    machines = Machines(
      settings,
      reach: (machine) => machine.name == second.name ? there : here,
      tunnels: FakeTunnels(),
    );
    await machines.load();
    await machines.add(second);
    operations = Operations();
    addTearDown(operations.dispose);
    host = WindowBlockHost('b', machines: machines, shell: ShellModel(), settings: settings);
    frame = _Frame(operations);
    host.frame = frame;
    addTearDown(() => machines.dispose());
    addTearDown(host.dispose);
    await pumpEventQueue();
    machines.select(machines.all.firstWhere((each) => each.name != second.name));
  });

  String hereId() => machines.current.name;

  // Harm: a block's order runs on the machine the person happens to look at.
  test('a start lands on the machine it names, never on the current one', () async {
    expect(hereId(), isNot('there'));
    final started = await host.startTask('there', _order());
    expect(there.orders.single.repository, 'r');
    expect(there.orders.single.given, {'issue.md': 'text'});
    expect(there.orders.single.parts.rights, ['push']);
    expect(here.orders, isEmpty);
    expect(started.task, const BlockTask(machine: 'there', project: 'p', name: 'p-made'));
    expect(started.row?.callerKey, 'k');
    expect(started.row?.name, 'made');
  });

  // Harm: a machine taken off the list is replaced by another, which then runs the order.
  test('a machine no longer listed starts, stops and answers nothing', () async {
    await machines.forget(second);
    expect((await _refused(host.startTask('there', _order()))).name, 'NoMachine');
    final task = const BlockTask(machine: 'there', project: 'p', name: 'p-mine');
    expect((await _refused(host.stopTask(task))).name, 'NoMachine');
    expect((await _refused(host.taskResult(task))).name, 'NoMachine');
    expect(here.orders, isEmpty);
    expect(here.stops, isEmpty);
  });

  // Harm: a block reads a machine nobody read yet as one with no tasks, and starts its work again.
  test('a list not read is null and never empty, and one lost is null again', () async {
    final tasks = host.tasks('there');
    expect(tasks.value?.map((each) => each.task.name), ['p-mine', 'p-other']);
    await machines.forget(second);
    expect(tasks.value, isNull);

    final silent = _Silent(const [])..listFails = const VarlinkDisconnected('gone');
    addTearDown(silent.stop);
    final settings = Settings(MemorySettingsStore());
    final others = Machines(settings, reach: (_) => silent, tunnels: FakeTunnels());
    await others.load();
    final otherHost = WindowBlockHost('b', machines: others, shell: ShellModel(), settings: settings);
    addTearDown(others.dispose);
    addTearDown(otherHost.dispose);
    await pumpEventQueue();
    expect(otherHost.tasks(others.current.name).value, isNull);
    expect((await _refused(otherHost.readTasks(others.current.name))).byMachine, isFalse);
  });

  test('the tasks change as the machine says', () async {
    final tasks = host.tasks('there');
    there.bringsUp(_task('p-new', key: 'x'));
    await pumpEventQueue();
    expect(tasks.value?.last.callerKey, 'x');
    expect(await host.readTasks('there'), hasLength(3));
  });

  // Harm: the block, and the planner behind it, take a refusal for another by its wire name alone.
  test('a refusal keeps the machine\'s own name, its parameters and words', () async {
    there.fails = const VarlinkException('org.fuin.porelo.Tasks1.StartRuleBroken', {'rule': 'rejectWithPush'});
    final refused = await _refused(host.startTask('there', _order()));
    expect(refused.name, 'StartRuleBroken');
    expect(refused.parameters, {'rule': 'rejectWithPush'});
    expect(refused.byMachine, isTrue);
    expect(refused.words, contains('there refused the start'));
    expect(refused.words, isNot(contains('org.fuin')));
  });

  // Harm: a start whose answer was lost is taken for refused and started a second time.
  test('an answer that was lost is no refusal', () async {
    there.fails = const VarlinkDisconnected('cut');
    await expectLater(host.startTask('there', _order()), throwsA(isA<BlockUnanswered>()));
  });

  test('a sign-in needed is offered on that machine and said', () async {
    there.fails = const VarlinkException('org.fuin.porelo.Tasks1.SignInNeeded', {'agent': 'a'});
    final refused = await _refused(host.startTask('there', _order()));
    expect(refused.name, 'SignInNeeded');
    expect(refused.parameters['agent'], 'a');
    expect(refused.words, endsWith('Needs you offers its sign-in.'));
    expect(frame.signIns, [('there', 'a')]);
    expect(host.signInNeeded('there', 'a', 'A'), isTrue);
  });

  // Harm: an operation opens over what the person does, for a start nobody pressed.
  test('a pressed start opens its operation at once, an unpressed one opens none and is listed', () async {
    there.holding = Completer<void>();
    final unpressed = host.startTask('there', _order(key: 'one'));
    await pumpEventQueue();
    expect(operations.all.single.title, 'Start it');
    expect(frame.opened, isEmpty);
    final pressed = host.startTask('there', _order(key: 'two', pressed: true));
    await pumpEventQueue();
    expect(frame.opened, [operations.all.last.id]);
    there.holding!.complete();
    await Future.wait([unpressed, pressed]);
    await pumpEventQueue();
    expect(operations.all.where((each) => each.running), isEmpty);
  });

  // Harm: a second ask while the person still answers the first opens a second terminal, or is answered by another
  // forge's hand-on.
  test('one unlock and one hand-on run at a time, and each answer is its own', () async {
    final unlocks = [host.unlockVault(hereId()), host.unlockVault(hereId())];
    await pumpEventQueue();
    expect(frame.unlocks, hasLength(1));
    frame.unlocks.single.complete(false);
    expect(await Future.wait(unlocks), [false, false]);

    final first = host.handOnForgeToken(hereId(), 'https://github.com');
    final same = host.handOnForgeToken(hereId(), 'https://github.com');
    expect(await host.handOnForgeToken(hereId(), 'https://forge.example.org'), isFalse);
    expect(frame.handings.map((each) => each.$1), ['https://github.com']);
    frame.handings.single.$2.complete(true);
    expect(await Future.wait([first, same]), [true, true]);
    await expectLater(host.handOnForgeToken('there', 'https://github.com'), throwsA(isA<BlockRefusal>()));
  }, skip: Platform.isWindows ? 'this computer is a WSL distribution there, which this fleet does not list' : null);

  // Harm: two tasks work the same order.
  test('one key starts once while its call runs, and on another machine apart', () async {
    there.holding = Completer<void>();
    final first = host.startTask('there', _order());
    await pumpEventQueue();
    final again = await _refused(host.startTask('there', _order()));
    expect(again.name, 'AlreadyStarting');
    expect(again.byMachine, isFalse);
    await host.startTask(hereId(), _order());
    there.holding!.complete();
    await first;
    expect(there.orders, hasLength(1));
    await host.startTask('there', _order());
    expect(there.orders, hasLength(2), reason: 'the key is free once its call ended');
  });

  // Harm: an order is started with less than it says, or with the machine's default rights.
  test('an order that does not stand starts nothing', () async {
    for (final parts in <Map<String, Object?>>[
      const {'projectServices': true},
      const {'rights': <String>[]},
      const {
        'rights': <Object>[1],
        'projectServices': true,
      },
      const {'rights': <String>[], 'projectServices': true, 'later': true},
      const {'rights': <String>[], 'projectServices': 'yes'},
      // An account to write as is no part of a start any more: Porelo refuses it, so the window starts nothing.
      const {'rights': <String>[], 'projectServices': true, 'writeAs': 'review'},
    ]) {
      expect((await _refused(host.startTask('there', _order(parts: parts)))).name, 'UnknownOrder', reason: '$parts');
    }
    expect(there.orders, isEmpty);
    expect(operations.all, isEmpty);
  });

  test('a discussion is asked of the machine first', () async {
    there.discussionRefused = 'It needs a newer Porelo.';
    expect(await host.whyNotStart('there', discussion: true), 'It needs a newer Porelo.');
    expect(await host.whyNotStart('there'), isNull);
    final refused = await _refused(host.startTask('there', _order(repository: null)));
    expect(refused.words, 'It needs a newer Porelo.');
    there.discussionRefused = null;
    await host.startTask('there', _order(repository: null));
    expect(there.orders.single.repository, isNull);
  });

  // Harm: a block's broken listener ends a start that runs.
  test('a listener that throws does not end the start', () async {
    there.says = [const StartLine('one')];
    final started = await host.startTask('there', _order(), onEvent: (_) => throw StateError('broken'));
    expect(started.task.name, 'p-made');
  });

  // Harm: one machine's task is stopped for another's of the same name, or another project's.
  test('a stop reaches the task it names alone, and one the machine holds back is refused', () async {
    await host.stopTask(const BlockTask(machine: 'there', project: 'p', name: 'p-mine'));
    expect(there.stops, ['p-mine']);
    expect(here.stops, isEmpty);
    final other = await _refused(host.stopTask(const BlockTask(machine: 'there', project: 'q', name: 'p-other')));
    expect(other.name, 'NoTask');
    there.outcome = 'HOLDS_WORK';
    final kept = await _refused(host.stopTask(const BlockTask(machine: 'there', project: 'p', name: 'p-other')));
    expect(kept.name, 'HOLDS_WORK');
    expect(there.stops, ['p-mine']);
  });

  test('a result is the machine\'s own, and none handed back is refused', () async {
    const task = BlockTask(machine: 'there', project: 'p', name: 'p-mine');
    expect((await _refused(host.taskResult(task))).name, 'NoResult');
    there.handed = const TaskResult(name: 'out.json', state: ResultState.handed, bytes: 2, content: '{}');
    final result = await host.taskResult(task);
    expect((result.name, result.state, result.bytes, result.content), ('out.json', 'handed', 2, '{}'));
  });

  // Harm: a task that runs is told as refused, since its list could not be read after it.
  test('a list that fails after the start leaves the start standing', () async {
    there.holding = Completer<void>();
    final starting = host.startTask('there', _order());
    await pumpEventQueue();
    there.listFails = const VarlinkDisconnected('gone');
    there.holding!.complete();
    final started = await starting;
    expect(started.task.name, 'p-made');
    expect(started.row, isNull);
  });

  // Harm: work that runs is told as refused, and its order is started a second time.
  test('an error once the agent runs is no refusal', () async {
    there
      ..says = [const StartStep(step: 'AGENT', state: 'STARTED', text: 'runs', waitingOn: '', cause: '')]
      ..fails = const VarlinkException('org.fuin.porelo.Tasks1.ListFailed', {'detail': 'no list'});
    await expectLater(host.startTask('there', _order()), throwsA(isA<BlockUnanswered>()));
  });

  test('a start that names no task is found by its key, and else is no refusal', () async {
    there.unnamed = true;
    expect((await host.startTask('there', _order())).task.name, 'p-made');
    await expectLater(host.startTask('there', _order(key: null)), throwsA(isA<BlockUnanswered>()));
    expect(operations.all.where((each) => each.running), isEmpty);
  });

  // Harm: the operation of a refused start turns for ever.
  test('a sign-in that cannot be offered leaves the refusal and ends the operation', () async {
    frame.offerFails = true;
    there.fails = const VarlinkException('org.fuin.porelo.Tasks1.SignInNeeded', {'agent': 'a'});
    final refused = await _refused(host.startTask('there', _order()));
    expect(refused.name, 'SignInNeeded');
    expect(refused.words, isNot(contains('Needs you')));
    await pumpEventQueue();
    expect(operations.all.where((each) => each.running), isEmpty);
  });

  // Harm: a task that was stopped is told as not stopped.
  test('a list that fails after a stop leaves it stopped', () async {
    there.refreshFails = const VarlinkException('org.fuin.porelo.Tasks1.NoList', {'detail': 'no projects'});
    await host.stopTask(const BlockTask(machine: 'there', project: 'p', name: 'p-mine'));
    expect(there.stops, ['p-mine']);
  });

  // Harm: one project's result is read as another's.
  test('a result of another project is refused', () async {
    there.handed = const TaskResult(name: 'out.json', state: ResultState.handed, bytes: 2, content: '{}');
    final refused = await _refused(host.taskResult(const BlockTask(machine: 'there', project: 'q', name: 'p-mine')));
    expect(refused.name, 'NoTask');
  });

  // Harm: two blocks start the same order twice.
  test('one key starts once over every block of the window', () async {
    final window = BlockWindow.of(
      (hostOf) =>
          [FakeBlock(id: 'one', name: 'One'), FakeBlock(id: 'two', name: 'Two')]
            ..forEach((each) => hosts[each.id] = hostOf(each.id)),
      machines: machines,
      shell: ShellModel(),
      settings: machines.settings,
    );
    addTearDown(window.dispose);
    there.holding = Completer<void>();
    final first = hosts['one']!.startTask('there', _order());
    await pumpEventQueue();
    expect((await _refused(hosts['two']!.startTask('there', _order()))).name, 'AlreadyStarting');
    there.holding!.complete();
    await first;
  });
}

final hosts = <String, BlockHost>{};
