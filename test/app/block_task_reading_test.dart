import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/block_host.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';

import '../features/support/world.dart';

Task _task(String container, {String key = ''}) => Task.from({
  'name': container,
  'task': container.split('-').last,
  'project': 'p',
  'running': true,
  'callerKey': key,
});

/// A machine whose task list fails as it is told.
class _Machine extends FakeBackend {
  _Machine(super.tasks);

  Object? listFails;

  @override
  Future<List<Task>> tasks() async {
    if (listFails case final failure?) throw failure;
    return super.tasks();
  }
}

/// A machine that never answers.
class _Silent extends _Machine {
  _Silent(super.tasks);

  @override
  Future<ServiceInfo> open() => throw const VarlinkDisconnected('nothing there');
}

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
    host = WindowBlockHost('b', machines: machines, shell: ShellModel(), settings: settings);
    addTearDown(() => machines.dispose());
    addTearDown(host.dispose);
    await pumpEventQueue();
    machines.select(machines.all.firstWhere((each) => each.name != second.name));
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
    final lost = await _refused(otherHost.readTasks(others.current.name));
    expect(lost.name, 'NotAnswered');
    expect(lost.byMachine, isFalse);
  });

  test('the tasks change as the machine says', () async {
    final tasks = host.tasks('there');
    there.bringsUp(_task('p-new', key: 'x'));
    await pumpEventQueue();
    expect(tasks.value?.last.callerKey, 'x');
    expect(await host.readTasks('there'), hasLength(3));
  });

  // Harm: a machine taken off the list is replaced by another, whose tasks the block then reads as its own.
  test('a machine no longer listed answers nothing', () async {
    await machines.forget(second);
    expect((await _refused(host.readTasks('there'))).name, 'NoMachine');
    expect((await _refused(host.whyNotStart('there', discussion: true))).name, 'NoMachine');
  });

  // Harm: the block, and the planner behind it, take a refusal for another by its wire name alone.
  test("a refusal keeps the machine's own name, its parameters and words", () async {
    there.listFails = const VarlinkException('org.fuin.porelo.Tasks1.StartRuleBroken', {'rule': 'rejectWithPush'});
    final refused = await _refused(host.readTasks('there'));
    expect(refused.name, 'StartRuleBroken');
    expect(refused.parameters, {'rule': 'rejectWithPush'});
    expect(refused.byMachine, isTrue);
    expect(refused.words, isNot(contains('org.fuin')));
  });

  // Harm: a list whose answer was lost is taken for the machine's refusal, or for an empty list.
  test('an answer that was lost is no refusal by the machine', () async {
    there.listFails = const VarlinkDisconnected('cut');
    final lost = await _refused(host.readTasks('there'));
    expect(lost.name, 'NotAnswered');
    expect(lost.byMachine, isFalse);
  });

  // Harm: a block asks a discussion of a machine that cannot hold one, and the person reads nothing of why.
  test("why a discussion cannot start is the machine's own words, and nothing is asked for other work", () async {
    there.discussionRefused = 'It needs a newer Porelo.';
    expect(await host.whyNotStart('there', discussion: true), 'It needs a newer Porelo.');
    expect(await host.whyNotStart('there'), isNull);
    there.discussionRefused = null;
    expect(await host.whyNotStart('there', discussion: true), isNull);
  });
}
