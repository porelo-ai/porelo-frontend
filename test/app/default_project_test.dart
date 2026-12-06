import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/default_project.dart';
import 'package:porelo_frontend/src/app/fleet_model.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';

import '../features/support/world.dart';

class _Machines extends Machines {
  _Machines(super.settings, {super.reach, super.tunnels});
  bool unwatched = false;

  @override
  FleetModel? watching(Machine machine) => unwatched ? null : super.watching(machine);
}

class _Backend extends FakeBackend {
  _Backend(this.steps) : super(World.work);
  final List<String> steps;
  final reads = <Completer<List<DefaultRepository>>>[];
  bool recordRefresh = false;

  @override
  Future<List<DefaultRepository>> defaultRepositories() {
    steps.add('read');
    final read = Completer<List<DefaultRepository>>();
    reads.add(read);
    return read.future;
  }

  @override
  Future<List<Project>> projects() {
    if (recordRefresh) steps.add('refresh');
    return super.projects();
  }
}

const _repository = DefaultRepository(name: 'api', upstream: 'https://example.org/api', checkout: '', claimedBy: '');

class _Window {
  _Window(this.machines, this.backend, this.steps, this.backends);
  final _Machines machines;
  final _Backend backend;
  final List<String> steps;
  final Map<String, _Backend> backends;
  final shell = ShellModel();
  final removal = Completer<String>();
  final removed = <({Object backend, String machine, String repository})>[];
  final said = <({String words, Machine? machine})>[];
  final notWatched = <Machine>[];
  bool open = true;

  late final defaults = DefaultProject(
    machines: machines,
    shell: shell,
    takeOut: (backend, machine, repository) {
      removed.add((backend: backend, machine: machine, repository: repository));
      steps.add('remove');
      return removal.future;
    },
    say: (words, {on}) => said.add((words: words, machine: on)),
    notWatchedYet: notWatched.add,
    changed: () => steps.add('changed'),
    open: () => open,
  );

  Future<Machine> add(String name) async {
    final machine = Machine(name: name, socketPath: '/tmp/$name.sock');
    backends[name] = _Backend(steps)..nodeId = name;
    await machines.add(machine);
    await machines.of(machine).untilAsked();
    await Future<void>(() {});
    return machine;
  }

  Machine get machine => machines.current;
  FleetModel get fleet => machines.of(machine);
}

Future<_Window> _open() async {
  final settings = Settings(MemorySettingsStore());
  await settings.load();
  final steps = <String>[];
  final backend = _Backend(steps)..nodeId = 'local';
  final backends = <String, _Backend>{Machine.local().name: backend};
  final machines = _Machines(settings, reach: (machine) => backends[machine.name]!, tunnels: FakeTunnels());
  await machines.of(machines.current).untilAsked();
  await Future<void>(() {});
  final window = _Window(machines, backend, steps, backends);
  addTearDown(() {
    window.shell.dispose();
    machines.dispose();
    settings.dispose();
  });
  return window;
}

Future<void> _answer(Completer<List<DefaultRepository>> read, List<DefaultRepository> answer) async {
  read.complete(answer);
  await read.future;
}

void main() {
  // Harm: repeated drawing floods the backend or shows an empty list before its answer arrives.
  test('one place reads once and stays unknown until the answer arrives', () async {
    final window = await _open();
    expect(window.defaults.on(window.machine), isNull);
    expect(window.defaults.on(window.machine), isNull);
    expect(window.backend.reads, hasLength(1));
    await _answer(window.backend.reads.single, <DefaultRepository>[_repository]);
    expect(window.defaults.on(window.machine), <DefaultRepository>[_repository]);
    expect(window.backend.reads, hasLength(1));
    expect(window.steps, <String>['read', 'changed']);
  });

  // Harm: a stale answer overwrites the repositories of the place just opened.
  test('a new place reads again and ignores the earlier answer', () async {
    final window = await _open();
    window.defaults.on(window.machine);
    window.shell.choosePlace(ShellPlace(Section.machine, machine: window.machine));
    expect(window.defaults.on(window.machine), isNull);
    expect(window.backend.reads, hasLength(2));
    await _answer(window.backend.reads.last, const <DefaultRepository>[]);
    await _answer(window.backend.reads.first, <DefaultRepository>[_repository]);
    expect(window.defaults.on(window.machine), isEmpty);
    expect(window.steps.where((step) => step == 'changed'), hasLength(1));
  });

  // Harm: a late read redraws a window that has released its views.
  test('a read completing after the window closes changes nothing', () async {
    final window = await _open();
    window.defaults.on(window.machine);
    window.open = false;
    await _answer(window.backend.reads.single, <DefaultRepository>[_repository]);
    expect(window.defaults.on(window.machine), isNull);
    expect(window.steps, <String>['read']);
    expect(window.said, isEmpty);
  });

  // Harm: an unreadable default project is mistaken for an empty one.
  test('a refused read stays unknown and says the failure on its machine', () async {
    final window = await _open();
    window.defaults.on(window.machine);
    final read = window.backend.reads.single;
    final caught = read.future.then<void>((_) {}, onError: (Object _) {});
    read.completeError(Exception('default is unavailable'));
    await caught;
    expect(window.defaults.on(window.machine), isNull);
    expect(window.said.single.machine, window.machine);
    expect(window.said.single.words, contains('default is unavailable'));
    expect(window.steps, <String>['read']);
  });

  // Harm: a stale read failure replaces the status of the place just opened.
  test('a refused read from the previous place says nothing', () async {
    final window = await _open();
    window.defaults.on(window.machine);
    final old = window.backend.reads.single;
    window.shell.choosePlace(ShellPlace(Section.machine, machine: window.machine));
    window.defaults.on(window.machine);
    final caught = old.future.then<void>((_) {}, onError: (Object _) {});
    old.completeError(Exception('old failure'));
    await caught;
    await _answer(window.backend.reads.last, <DefaultRepository>[_repository]);
    expect(window.said, isEmpty);
    expect(window.defaults.on(window.machine), <DefaultRepository>[_repository]);
  });

  // Harm: a repository is removed using an absent machine connection.
  test('an unwatched machine is reported without starting removal', () async {
    final window = await _open();
    window.machines.unwatched = true;
    await window.defaults.takeOutOfDefault(window.machine, 'api');
    expect(window.notWatched, <Machine>[window.machine]);
    expect(window.defaults.taking, isEmpty);
    expect(window.removed, isEmpty);
    expect(window.steps, isEmpty);
  });

  // Harm: two removals on the same machine overwrite each other's answer.
  test('a second removal on one machine is ignored until the first finishes', () async {
    final window = await _open();
    final removing = window.defaults.takeOutOfDefault(window.machine, 'api');
    expect(window.defaults.taking, <String>{window.machine.name});
    await window.defaults.takeOutOfDefault(window.machine, 'web');
    expect(window.removed, <({Object backend, String machine, String repository})>[
      (backend: window.backend, machine: window.machine.name, repository: 'api'),
    ]);
    window.removal.complete('api removed');
    await pumpEventQueue();
    await _answer(window.backend.reads.single, const <DefaultRepository>[]);
    await removing;
    expect(window.defaults.taking, isEmpty);
    expect(window.fleet.status, 'api removed');
  });

  // Harm: a removal on one machine prevents independent work on another machine.
  test('removals on different machines proceed independently', () async {
    final window = await _open();
    final other = await window.add('other');
    final otherBackend = window.backends[other.name]!;
    final here = window.defaults.takeOutOfDefault(window.machine, 'api');
    final there = window.defaults.takeOutOfDefault(other, 'web');
    expect(window.defaults.taking, <String>{window.machine.name, other.name});
    expect(window.removed, <({Object backend, String machine, String repository})>[
      (backend: window.backend, machine: window.machine.name, repository: 'api'),
      (backend: otherBackend, machine: other.name, repository: 'web'),
    ]);
    window.removal.complete('repository removed');
    await pumpEventQueue();
    await _answer(window.backend.reads.single, const <DefaultRepository>[]);
    await _answer(otherBackend.reads.single, const <DefaultRepository>[]);
    await Future.wait(<Future<void>>[here, there]);
    expect(window.defaults.taking, isEmpty);
    expect(window.fleet.status, 'repository removed');
    expect(window.machines.of(other).status, 'repository removed');
  });

  // Harm: a failed removal leaves the machine permanently busy or hides its reason under refresh output.
  test('a failed removal clears its mark and says the failure after reading and refreshing', () async {
    final window = await _open();
    window.backend.recordRefresh = true;
    final removing = window.defaults.takeOutOfDefault(window.machine, 'api');
    window.removal.completeError(Exception('repository is held'));
    await pumpEventQueue();
    expect(window.defaults.taking, isEmpty);
    expect(window.steps, <String>['changed', 'remove', 'changed', 'read']);
    await _answer(window.backend.reads.single, const <DefaultRepository>[]);
    await removing;
    expect(window.steps.last, 'refresh');
    expect(window.fleet.status, contains('repository is held'));
    expect(window.said, isEmpty);
  });

  // Harm: a successful answer is overwritten by refresh output or the old repository list remains visible.
  test('a removal reads default again and refreshes before saying its result', () async {
    final window = await _open();
    window.defaults.on(window.machine);
    await _answer(window.backend.reads.single, <DefaultRepository>[_repository]);
    window.steps.clear();
    window.backend.recordRefresh = true;
    window.fleet.addListener(() {
      if (window.fleet.status == 'api removed' && !window.steps.contains('said')) window.steps.add('said');
    });
    final removing = window.defaults.takeOutOfDefault(window.machine, 'api');
    window.removal.complete('api removed');
    await pumpEventQueue();
    await _answer(window.backend.reads.last, const <DefaultRepository>[]);
    await removing;
    expect(window.defaults.on(window.machine), isEmpty);
    expect(window.steps, <String>['changed', 'remove', 'changed', 'read', 'changed', 'refresh', 'said']);
    expect(window.fleet.status, 'api removed');
  });

  // Harm: a removal that ends after the window closed redraws a window that is gone.
  test('a removal ending after the window closed changes nothing on screen', () async {
    final window = await _open();
    final removing = window.defaults.takeOutOfDefault(window.machine, 'api');
    window.open = false;
    window.steps.clear();
    window.removal.completeError(Exception('repository is held'));
    await pumpEventQueue();
    await _answer(window.backend.reads.single, const <DefaultRepository>[]);
    await removing;
    expect(window.defaults.taking, isEmpty);
    expect(window.steps, isNot(contains('changed')));
  });
}
