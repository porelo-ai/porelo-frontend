import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/agent_sign_in.dart';
import 'package:porelo_frontend/src/app/device_key.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';
import 'package:porelo_frontend/src/app/fleet_model.dart';
import 'package:porelo_frontend/src/app/machine_actions.dart';
import 'package:porelo_frontend/src/app/machine_tools.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/operations.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/app/start_agents.dart';
import 'package:porelo_frontend/src/app/start_form.dart';
import 'package:porelo_frontend/src/app/start_refusals.dart';
import 'package:porelo_frontend/src/app/start_terminals.dart';
import 'package:porelo_frontend/src/app/start_work.dart';
import 'package:porelo_frontend/src/app/templates.dart';

import '../features/support/world.dart';

class _Machines extends Machines {
  _Machines(super.settings, {super.reach, super.tunnels});
  bool unwatched = false;

  @override
  FleetModel? watching(Machine machine) => unwatched ? null : super.watching(machine);
}

class _StartWork extends StartWork {
  _StartWork(this.steps);
  final List<String> steps;
  FleetBackend? backend;
  FleetBackend? openedBackend;
  Project? openedProject;
  String? openedRepository;
  Template? template;
  Task? task;
  final reading = Completer<void>();
  List<String>? elsewhereWhenOpened;
  Future<List<String>> Function()? keysWhenOpened;

  @override
  FleetBackend? get openedOn => backend;

  void record(FleetBackend on, Project project) {
    backend = openedBackend = on;
    this.project = openedProject = project;
    elsewhereWhenOpened = List<String>.of(runningElsewhere);
    keysWhenOpened = publishedHostKeys;
  }

  @override
  Future<void> open(FleetBackend backend, Project project, {String? repository, CheckoutHere? checkout}) {
    record(backend, project);
    openedRepository = repository;
    steps.add('open');
    return reading.future;
  }

  @override
  Future<void> openFrom(FleetBackend backend, Project project, Template template) {
    record(backend, project);
    this.template = template;
    steps.add('template');
    return reading.future;
  }

  @override
  Future<void> continueFrom(FleetBackend backend, Project project, Task task) {
    record(backend, project);
    this.task = task;
    steps.add('continue');
    return reading.future;
  }

  @override
  void close() {
    steps.add('close');
    backend = null;
    super.close();
  }
}

class _Window implements MachineWindow {
  _Window(this.machines, this.backend, this.settings, this.backends);
  final _Machines machines;
  final FakeBackend backend;
  final Settings settings;
  final Map<String, FakeBackend> backends;
  final steps = <String>[];
  final shell = ShellModel();
  final operations = Operations(now: () => DateTime.fromMillisecondsSinceEpoch(0));
  final agents = StartAgents();
  final needed = SignInsNeeded();
  final afterFailure = <String, SigningIn>{};
  final tools = <Machine, MachineTools>{};
  final said = <({String words, Machine? machine})>[];
  final began = <Machine>[];
  final keys = <String>['published-key'];
  bool open = true;
  String? waits;
  Project? taskProject;
  StartFormHandlers? handlers;
  Future<void> Function(StartFormHandlers)? whileShown;

  late final starting = _StartWork(steps);
  late final templates = Templates(settings);
  late final actions = MachineActions(machines: machines, operations: operations, window: this);
  late final terminals = StartTerminals(
    machines: machines,
    starting: starting,
    terminal:
        ({
          required title,
          required explanation,
          required machine,
          required command,
          forwardsALoginReply = false,
          stillWorking,
          cancel,
          whatCameOfIt,
        }) async {
          steps.add('terminal ${machine.name}');
          return (started: false, code: null);
        },
    grant: (_) async => steps.add('grant'),
    openTheVault: (machine) async => steps.add('vault ${machine.name}'),
    notWatchedYet: notWatchedYet,
    open: () => open,
    hostConnections: () => null,
    organization: () => null,
  );

  Future<List<String>> publishedHostKeys() async => keys;

  late final form = StartForm(
    machines: machines,
    starting: starting,
    templates: templates,
    startingAgents: agents,
    signInsNeeded: needed,
    signInsAfterAFailedStart: afterFailure,
    actions: actions,
    terminals: terminals,
    operations: operations,
    shell: shell,
    toolsFor: (machine) => tools.putIfAbsent(machine, () => MachineTools(MemoryDeviceKeyStore())),
    notWatchedYet: notWatchedYet,
    say: (words, {on}) => said.add((words: words, machine: on)),
    waitWhyNot: (machine, project) {
      steps.add('wait ${machine.name} $project');
      return waits;
    },
    publishedHostKeys: publishedHostKeys,
    startInDefault: () async => steps.add('default'),
    projectOf: (_) => taskProject,
    begin: (machine) {
      began.add(machine);
      return true;
    },
    showForm: (handlers) async {
      this.handlers = handlers;
      steps.add('show ${handlers.machine}');
      await whileShown?.call(handlers);
    },
    showAgents: (starting, {required onLogIn, required onStoreTheMissing}) async => steps.add('wizard'),
    open: () => open,
  );

  FleetModel get fleet => machines.of(machines.current);

  @override
  bool stillThere(Machine machine) => open && machines.all.contains(machine);

  @override
  void notWatchedYet([Machine? machine]) => steps.add('not watched ${machine?.name ?? machines.current.name}');

  @override
  void say(String words, Machine machine) => said.add((words: words, machine: machine));

  @override
  Future<int?> inATerminal(
    Machine machine, {
    required String title,
    required String explanation,
    required List<String> command,
    bool forwardsALoginReply = false,
  }) async {
    steps.add('terminal ${machine.name}');
    return null;
  }

  Future<Machine> add(String name, List<Task> tasks) async {
    final machine = Machine(name: name, socketPath: '/tmp/$name.sock');
    backends[name] = FakeBackend(tasks)..nodeId = name;
    await machines.add(machine);
    await machines.of(machine).untilAsked();
    await Future<void>(() {});
    return machine;
  }

  void dispose() {
    if (!starting.reading.isCompleted) starting.reading.complete();
    starting.dispose();
    agents.dispose();
    needed.dispose();
    for (final signIn in afterFailure.values) {
      signIn.dispose();
    }
    for (final tool in tools.values) {
      tool.dispose();
    }
    templates.dispose();
    operations.dispose();
    shell.dispose();
    machines.dispose();
    settings.dispose();
  }
}

Future<_Window> _open() async {
  final settings = Settings(MemorySettingsStore());
  await settings.load();
  final backend = FakeBackend(World.work)..nodeId = 'local';
  final backends = <String, FakeBackend>{Machine.local().name: backend};
  final machines = _Machines(settings, reach: (machine) => backends[machine.name]!, tunnels: FakeTunnels());
  await machines.of(machines.current).untilAsked();
  await Future<void>(() {});
  final window = _Window(machines, backend, settings, backends);
  window.fleet.selectProject('checkout');
  addTearDown(window.dispose);
  return window;
}

Project _project(String name, {bool carried = false}) => Project.from(<String, dynamic>{
  'name': name,
  'securityClass': 'guarded',
  'file': carried ? '' : '/srv/$name/project.yml',
  'carried': carried,
});

Task _task(String project, {required bool running, String activity = 'WORKING'}) =>
    Task.from(<String, dynamic>{'name': 'work', 'project': project, 'running': running, 'activity': activity});

const _job = Template(name: 'inspect', project: 'checkout', agent: 'helper', mode: Mode.agent, prompt: 'Read');

void main() {
  // Harm: a start uses a machine whose connection has not opened.
  test('an unwatched machine starts nothing', () async {
    final window = await _open();
    window.machines.unwatched = true;
    await window.form.startWork();
    expect(window.steps, <String>['not watched ${window.machines.current.name}']);
    expect(window.starting.openedProject, isNull);
    expect(window.backend.starts, isEmpty);
  });

  // Harm: starting in default bypasses the repository choice.
  test('default delegates to the repository-first start without opening this form', () async {
    final window = await _open();
    window.backend.theProjectsItHas.add(_project(defaultProject));
    await window.fleet.refresh(quietly: true);
    window.fleet.selectProject(defaultProject);
    await window.form.startWork();
    expect(window.steps, <String>['default']);
    expect(window.starting.openedProject, isNull);
    expect(window.handlers, isNull);
  });

  // Harm: work is taken or offered on a machine that waits for the token.
  test('a waiting machine says its reason and opens no form', () async {
    final window = await _open();
    window.waits = 'The machine waits for the token.';
    await window.form.startWork();
    expect(window.fleet.status, window.waits);
    expect(window.steps, <String>['wait ${window.machines.current.name} checkout']);
    expect(window.backend.taken, isEmpty);
    expect(window.handlers, isNull);
  });

  // Harm: a refused carried project still opens a start form as if it were usable.
  test('a carried project that cannot be taken says why and never opens', () async {
    final window = await _open();
    window.backend
      ..theProjectsItHas.add(_project('shared', carried: true))
      ..takeAnswers = const TakenProject(words: 'upstream refused access');
    await window.fleet.refresh(quietly: true);
    window.fleet.selectProject('shared');
    await window.form.startWork();
    expect(window.backend.taken, <String>['shared']);
    expect(window.fleet.status, contains('upstream refused access'));
    expect(window.starting.openedProject, isNull);
    expect(window.handlers, isNull);
  });

  // Harm: the start form opens without its host keys or waits for backend reads before answering the press.
  test('a start installs its context before opening and shows the form while reading', () async {
    final window = await _open();
    await window.add('busy', <Task>[_task('checkout', running: true)]);
    var changedProject = false;
    await window.form.startWork(repository: 'api', onChangeProject: () => changedProject = true);
    expect(window.starting.openedBackend, same(window.backend));
    expect(window.starting.openedProject?.name, 'checkout');
    expect(window.starting.openedRepository, 'api');
    expect(window.starting.keysWhenOpened, window.publishedHostKeys);
    expect(await window.starting.keysWhenOpened!(), same(window.keys));
    expect(window.starting.elsewhereWhenOpened, <String>['busy']);
    expect(window.starting.reading.isCompleted, isFalse);
    expect(window.steps, <String>[
      'wait ${window.machines.current.name} checkout',
      'open',
      'show ${window.machines.current.name}',
      'close',
    ]);
    window.handlers!.onChangeProject!();
    expect(changedProject, isTrue);
  });

  // Harm: a recurring job loses its selected template or starts on a different backend.
  test('a template opens through its own port with the selected project and backend', () async {
    final window = await _open();
    final project = window.fleet.selectedProject!.project;
    await window.form.startFromTemplate(_job);
    expect(window.starting.openedBackend, same(window.backend));
    expect(window.starting.template, same(_job));
    expect(window.starting.openedProject, same(project));
    expect(window.starting.keysWhenOpened, window.publishedHostKeys);
    expect(window.starting.reading.isCompleted, isFalse);
    expect(window.steps, <String>[
      'wait ${window.machines.current.name} checkout',
      'template',
      'show ${window.machines.current.name}',
      'close',
    ]);
  });

  // Harm: a late project answer opens a form after the window closes.
  test('closing the window before a start opens suppresses the form', () async {
    final window = await _open();
    window.open = false;
    await window.form.startWork();
    expect(window.starting.openedProject, isNull);
    expect(window.handlers, isNull);
  });

  // Harm: a continuation uses the selected project instead of the task's project.
  test('continuing work passes the task and its own project', () async {
    final window = await _open();
    final task = World.work.first;
    final own = window.taskProject = _project('task-project');
    await window.form.continueTheWork(task);
    expect(window.starting.openedBackend, same(window.backend));
    expect(window.starting.task, same(task));
    expect(window.starting.openedProject, same(own));
    expect(window.steps, <String>['continue', 'show ${window.machines.current.name}', 'close']);
  });

  // Harm: a form whose original machine is gone starts on the machine now selected.
  test('a form with no watched machine is closed without being shown', () async {
    final window = await _open();
    window.starting.backend = FakeBackend(const <Task>[]);
    await window.form.offerToStart();
    expect(window.steps, <String>['close']);
    expect(window.handlers, isNull);
    expect(window.began, isEmpty);
  });

  // Harm: closing a form leaves its sign-in wait attached or hides that the machine's login continues.
  test('closing the form leaves the sign-in and says so on its listed machine', () async {
    final window = await _open();
    final machine = window.machines.current;
    window.starting.signIn.starting = true;
    await window.form.offerToStart();
    expect(window.starting.signIn.starting, isFalse);
    expect(window.starting.signIn.attachHere, isNull);
    expect(window.said.single.machine, machine);
    expect(window.said.single.words, contains('goes on'));
    expect(window.steps, <String>['show ${machine.name}', 'close']);
  });

  // Harm: a start request from an old form is sent to a different machine selected meanwhile.
  test('the form handler retains its machine when selection changes', () async {
    final window = await _open();
    final original = window.machines.current;
    final other = await window.add('other', const <Task>[]);
    window.whileShown = (handlers) async {
      window.machines.select(other);
      handlers.onStart();
    };
    await window.form.offerToStart();
    expect(window.began, <Machine>[original]);
    expect(window.handlers!.machine, original.name);
  });

  // Harm: a warning names idle or unrelated machines and misses actual work elsewhere.
  test('running elsewhere lists only other machines with live work in that project', () async {
    final window = await _open();
    await window.add('busy', <Task>[_task('checkout', running: true), _task('checkout', running: true)]);
    await window.add('idle', <Task>[
      _task('checkout', running: false),
      _task('billing', running: true),
      _task('checkout', running: true, activity: 'DONE'),
      _task('checkout', running: true, activity: 'ENDED'),
    ]);
    expect(window.form.runningElsewhere('checkout'), <String>['busy']);
    expect(window.form.runningElsewhere('billing'), <String>['idle']);
    expect(window.form.runningElsewhere('missing'), isEmpty);
  });

  // Harm: closing a forgotten machine's form leaves a wait alive or writes to a different machine's status.
  test('a machine forgotten while the form is shown has its sign-in left without saying a result', () async {
    final window = await _open();
    final machine = await window.add('temporary', const <Task>[]);
    window.machines.select(machine);
    window.starting.backend = window.backends[machine.name];
    window.starting.signIn.starting = true;
    window.whileShown = (_) => window.machines.forget(machine);
    await window.form.offerToStart();
    expect(window.machines.all, isNot(contains(machine)));
    expect(window.starting.signIn.starting, isFalse);
    expect(window.starting.signIn.attachHere, isNull);
    expect(window.said, isEmpty);
    expect(window.steps, <String>['show ${machine.name}', 'close']);
  });

  // Harm: forgotten machines leave sign-in waits alive, or cleanup abandons sign-ins still watched.
  test('only sign-ins of forgotten backends are left across all owners', () async {
    final window = await _open();
    final forgotten = FakeBackend(const <Task>[]);
    window.starting.signIn
      ..unsaid(forgotten, 'helper')
      ..starting = true;
    window.agents.signing
      ..unsaid(window.backend, 'helper')
      ..starting = true;
    final gone = SigningIn()
      ..unsaid(forgotten, 'helper')
      ..asking = true;
    final kept = SigningIn()
      ..unsaid(window.backend, 'helper')
      ..asking = true;
    final noBackend = SigningIn()..starting = true;
    window.afterFailure.addAll(<String, SigningIn>{'gone': gone, 'kept': kept, 'new': noBackend});
    final neededHere = SigningIn()..starting = true;
    final neededGone = SigningIn()..starting = true;
    addTearDown(neededGone.dispose);
    window.needed.need(window.machines.current.name, 'helper', () => neededHere);
    window.needed.need('forgotten', 'helper', () => neededGone);

    window.form.leaveTheSignInsOfForgottenMachines();

    expect(window.starting.signIn.out, isFalse);
    expect(window.agents.signing.starting, isTrue);
    expect(gone.out, isFalse);
    expect(kept.asking, isTrue);
    expect(noBackend.starting, isTrue);
    expect(window.needed.all, <SigningIn>[neededHere]);
    expect(neededGone.starting, isFalse);
  });

  // Harm: a request to start agents uses an absent machine connection.
  test('starting agents on an unwatched machine only reports it', () async {
    final window = await _open();
    window.machines.unwatched = true;
    await window.form.startTheAgents('checkout');
    expect(window.steps, <String>['not watched ${window.machines.current.name}']);
    expect(window.backend.starts, isEmpty);
  });

  // Harm: inspecting a start creates work or uses a different project or repository.
  test('checking work requests a dry run and opens its operation', () async {
    final window = await _open();
    window.form.checkWorkCanStart(repository: 'api');
    expect(window.backend.launched, <bool>[true]);
    expect(window.backend.starts.single.project, 'checkout');
    expect(window.backend.starts.single.repository, 'api');
    final operation = window.operations.all.single;
    expect(operation.machine, window.machines.current.name);
    expect(window.shell.opened, isA<OperationOpened>().having((opened) => opened.id, 'operation', operation.id));
    await window.backend.launch.close();
  });
}
