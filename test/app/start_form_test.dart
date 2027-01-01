import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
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
import 'package:porelo_frontend/src/app/start_place.dart';
import 'package:porelo_frontend/src/app/start_refusals.dart';
import 'package:porelo_frontend/src/app/start_terminals.dart';
import 'package:porelo_frontend/src/app/start_work.dart';

import '../features/support/world.dart';
import '../support/said.dart' as answers;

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
  final reading = Completer<void>();

  @override
  FleetBackend? get openedOn => backend;

  void record(FleetBackend on, Project project) {
    backend = openedBackend = on;
    this.project = openedProject = project;
  }

  @override
  Future<void> open(FleetBackend backend, Project project, {String? repository, bool namesFirst = false}) {
    record(backend, project);
    openedRepository = repository;
    steps.add('open');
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
  bool open = true;
  String? waits;
  final defaultRepositories = <String?>[];
  StartFormHandlers? handlers;
  Future<void> Function(StartPlace)? whileShown;
  StartPlace? place;
  Set<String> noWork = <String>{};

  late final starting = _StartWork(steps);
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

  late final form = StartForm(
    machines: machines,
    starting: starting,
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
    startInDefault: ({repository}) async {
      defaultRepositories.add(repository);
      steps.add('default');
    },
    takesNoWork: (_, project) => noWork.contains(project),
    pickAtAForge: (_) async => null,
    begin: (machine) {
      began.add(machine);
      return true;
    },
    showForm: (place) async {
      this.place = place;
      handlers = place.handlers;
      steps.add('show ${place.machine?.name ?? 'no machine'}');
      await whileShown?.call(place);
    },
    showAgents: (starting, {required onLogIn, required onStoreTheMissing}) async => steps.add('wizard'),
    installAnAgent: (machine) async => steps.add('install an agent'),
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

Project _project(String name, {bool carried = false}) => Project.from(
  answers.said(contract.Project.fromJson, <String, dynamic>{
    'name': name,
    'securityClass': 'guarded',
    'file': carried ? '' : '/srv/$name/project.yml',
    'carried': carried,
  }),
);

Task _task(String project, {required bool running, String activity = 'WORKING'}) => Task.from(
  answers.said(contract.Task.fromJson, <String, dynamic>{
    'name': 'work',
    'project': project,
    'running': running,
    'activity': activity,
  }),
);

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

  // Harm: new work asked for on a machine being opened shows a form that can start nothing there, and no word why.
  test('new work on an unwatched machine only says so', () async {
    final window = await _open();
    final machine = await window.add('fresh', const <Task>[]);
    window.machines.unwatched = true;
    await window.form.startNew(on: machine);
    expect(window.steps, <String>['not watched fresh']);
    expect(window.place, isNull);
  });

  // Harm: another project chosen in the form opens a start on a machine the person took off the list.
  test('another project is not opened on a machine forgotten while the form is shown', () async {
    final window = await _open();
    final machine = await window.add('temporary', const <Task>[]);
    window.whileShown = (place) async {
      await place.chooseMachine(machine);
      await window.machines.forget(machine);
      await place.chooseProject('checkout');
      expect(place.problem, contains('temporary is not watched from here now'));
      expect(place.project, isNull);
    };
    await window.form.startNew();
    expect(window.place, isNotNull);
    expect(window.starting.openedProject, isNull);
  });

  // Harm: starting in default bypasses the repository choice.
  test('default delegates to the repository-first start without opening this form', () async {
    final window = await _open();
    window.backend.theProjectsItHas.add(_project(defaultProject));
    await window.fleet.refresh(quietly: true);
    window.fleet.selectProject(defaultProject);
    await window.form.startWork();
    expect(window.steps, <String>['default']);
    expect(window.defaultRepositories, <String?>[null]);
    expect(window.starting.openedProject, isNull);
    expect(window.handlers, isNull);
  });

  // Harm: work from a repository row loses the repository the person chose.
  test('default forwards the repository named by its row', () async {
    final window = await _open();
    window.backend.theProjectsItHas.add(_project(defaultProject));
    await window.fleet.refresh(quietly: true);
    window.fleet.selectProject(defaultProject);
    await window.form.startWork(repository: 'utils4j');
    expect(window.defaultRepositories, <String?>['utils4j']);
    expect(window.starting.openedProject, isNull);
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

  // Harm: the start form waits for backend reads before answering the press.
  test('a start installs its context before opening and shows the form while reading', () async {
    final window = await _open();
    await window.add('busy', <Task>[_task('checkout', running: true)]);
    await window.form.startWork(repository: 'api');
    expect(window.starting.openedBackend, same(window.backend));
    expect(window.starting.openedProject?.name, 'checkout');
    expect(window.starting.openedRepository, 'api');
    expect(window.starting.reading.isCompleted, isFalse);
    expect(window.steps, <String>[
      'wait ${window.machines.current.name} checkout',
      'open',
      'show ${window.machines.current.name}',
      'close',
    ]);
  });

  // Harm: work starts on a machine or in a project the person only looked at earlier, not one they chose.
  test('new work presets nothing where there is more than one to choose', () async {
    final window = await _open();
    await window.add('other', const <Task>[]);
    window.whileShown = (place) async {
      await pumpEventQueue();
      expect(place.machine, isNull, reason: 'the selected machine is no choice');
      await place.chooseMachine(window.machines.current);
      expect(place.project, isNull, reason: 'the selected project is none either, and neither is Default');
      expect(place.whyNot, 'Choose the project first.');
    };
    await window.form.startNew();
    expect(window.place, isNotNull);
    expect(window.starting.openedProject, isNull);
  });

  // Harm: a person on a new machine has to open a list to choose the one thing in it.
  test('new work takes the only machine there is, and the only project on it', () async {
    final window = await _open();
    window.backend.theProjectsItHas = <Project>[_project(defaultProject)];
    window.whileShown = (place) async {
      await pumpEventQueue();
      expect(place.machine, window.machines.current);
      expect(place.project, defaultProject);
      expect(place.whyNot, isNull);
      expect(place.chosenHere, isFalse, reason: 'the form is left without a question');
    };
    await window.form.startNew();
    expect(window.starting.openedBackend, same(window.backend));
    expect(window.starting.openedProject?.name, defaultProject);
  });

  test('the only project is chosen after the machine is changed, and when its list comes later', () async {
    final window = await _open();
    final fresh = await window.add('fresh', const <Task>[]);
    window.backends['fresh']!.theProjectsItHas = <Project>[_project(defaultProject)];
    window.whileShown = (place) async {
      await place.chooseMachine(window.machines.current);
      expect(place.project, isNull, reason: 'several there');
      await place.chooseMachine(fresh);
      expect(place.project, defaultProject);
    };
    await window.form.startNew();

    window.backends['fresh']!.theProjectsItHas = <Project>[_project(defaultProject), _project('billing')];
    window.whileShown = (place) async {
      await place.chooseMachine(fresh);
      expect(place.project, isNull);
      window.backends['fresh']!.theProjectsItHas = <Project>[_project(defaultProject)];
      await window.machines.of(fresh).refresh(quietly: true);
      await pumpEventQueue();
      expect(place.project, defaultProject);
    };
    await window.form.startNew();
  });

  // Harm: work started in a project its machine waits for the token of, which takes none there.
  test('a project that takes no work is not offered', () async {
    final window = await _open();
    window.noWork = <String>{'billing'};
    window.whileShown = (place) async {
      await pumpEventQueue();
      expect(place.projects.map((each) => each.name), isNot(contains('billing')));
      expect(place.projects.map((each) => each.name), contains('checkout'));
    };
    await window.form.startNew();
    expect(window.place, isNotNull);
  });

  // Harm: the start goes to the machine left, or into a project the new one does not have.
  test('another machine keeps the project only where it has it too', () async {
    final window = await _open();
    final here = window.machines.current;
    final twin = await window.add('twin', const <Task>[]);
    final lacking = await window.add('lacking', const <Task>[]);
    window.backends['lacking']!.theProjectsItHas = <Project>[_project(defaultProject), _project('billing')];
    window.whileShown = (place) async {
      await place.chooseMachine(here);
      await place.chooseProject('checkout');
      expect(window.starting.openedBackend, same(window.backend));
      await place.chooseMachine(twin);
      expect(place.project, 'checkout');
      await place.chooseMachine(lacking);
      expect(place.project, isNull);
      expect(window.starting.project, isNull, reason: 'nothing is left to start on the machine before');
      place.handlers!.onStart();
    };
    await window.form.startNew();
    expect(window.began, <Machine>[lacking]);
  });

  // Harm: work goes to a machine that is gone, or the person looks for one the list leaves out without a word.
  test('a machine that does not answer is listed as such, and is not taken though no other answers', () async {
    final window = await _open();
    final gone = await window.add('gone', const <Task>[]);
    window.backends['gone']!
      ..absent = const Disconnected('gone')
      ..lose();
    await pumpEventQueue();
    window.whileShown = (place) async {
      await pumpEventQueue();
      expect(place.machines, contains((machine: gone, answers: false)));
      expect(place.machine, isNull, reason: 'the one that answers is not the only one there is');
    };
    await window.form.startNew();
    expect(window.place, isNotNull);
  });

  // Harm: a machine refuses to list its projects, and the form waits for good with no word why.
  test('a machine that refuses the question says why, and can be chosen again', () async {
    final window = await _open();
    final here = window.machines.current;
    await window.add('other', const <Task>[]);
    window.backend.listingProjectsFails = const DaemonRefusal('org.example.Broken', <String, dynamic>{
      'message': 'the list cannot be read',
    });
    window.whileShown = (place) async {
      await place.chooseMachine(here);
      expect(place.asking, isNull);
      expect(place.problem, contains('the list cannot be read'));
      window.backend.listingProjectsFails = null;
      await place.chooseMachine(here);
      expect(place.problem, isNull);
      expect(place.whyNot, 'Choose the project first.');
    };
    await window.form.startNew();
    expect(window.place, isNotNull);
  });

  // Harm: a machine's late answer opens a start in a form the person closed, and the next form shows it.
  test('a form closed while its machine is asked opens nothing', () async {
    final window = await _open();
    window.backend
      ..theProjectsItHas = <Project>[_project(defaultProject)]
      ..readsTake = const Duration(milliseconds: 20);
    late Future<void> choosing;
    window.whileShown = (place) async {
      choosing = place.chooseMachine(window.machines.current);
    };
    await window.form.startNew();
    await choosing;
    await pumpEventQueue();
    expect(window.starting.openedProject, isNull);
  });

  // Harm: a late project answer opens a form after the window closes.
  test('closing the window before a start opens suppresses the form', () async {
    final window = await _open();
    window.open = false;
    await window.form.startWork();
    expect(window.starting.openedProject, isNull);
    expect(window.handlers, isNull);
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
    window.whileShown = (place) async {
      window.machines.select(other);
      place.handlers!.onStart();
    };
    await window.form.offerToStart();
    expect(window.began, <Machine>[original]);
    expect(window.handlers!.machine, original.name);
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
