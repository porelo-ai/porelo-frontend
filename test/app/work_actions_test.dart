import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart';
import 'package:porelo_frontend/src/app/fleet_model.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/run_here.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/app/start_work.dart';
import 'package:porelo_frontend/src/app/task_certifying.dart';
import 'package:porelo_frontend/src/app/work_actions.dart';
import 'package:porelo_host/porelo_host.dart' show HostCardSsh;

import '../features/support/world.dart';
import '../support/said.dart';

/// Machines that can say, while a test wants it, that none is watched, as while one is being opened.
class _Machines extends Machines {
  _Machines(super.settings, {super.reach, super.tunnels});

  bool unwatched = false;

  @override
  FleetModel? watching(Machine machine) => unwatched ? null : super.watching(machine);
}

/// A start form whose opening and choice of repository are recorded in [steps].
class _StartWork extends StartWork {
  _StartWork(this.steps);

  final List<String> steps;

  @override
  Future<void> open(FleetBackend backend, Project project, {String? repository, bool namesFirst = false}) async =>
      steps.add('open ${project.name}');

  @override
  void chooseRepository(String name) => steps.add('choose $name');
}

/// The window's side of work, recording each step in [steps] and answering as the test set it.
class _Window {
  _Window(this.steps);

  final List<String> steps;

  bool there = true;

  /// How many more times it answers that it is still there before it goes, where set.
  int? goesAfter;

  /// Why the machine takes no work in a project, where it waits for the token.
  String? waits;

  bool stillThere() {
    if (goesAfter case final left?) {
      if (left == 0) there = false;
      goesAfter = left - 1;
    }
    return there;
  }

  String? waitWhyNot(Machine machine, String project) {
    steps.add('wait? ${machine.name} $project');
    return waits;
  }

  Future<void> startWorkIn(
    WorkActions actions,
    String name, {
    String? repository,
    List<String> notes = const <String>[],
  }) => actions.startWorkIn(
    name,
    repository: repository,
    notes: notes,
    say: (words) => steps.add('say $words'),
    notWatchedYet: () => steps.add('not watched'),
    waitWhyNot: waitWhyNot,
    stillThere: stillThere,
    offerWhatTheHostHas: (project) async => steps.add('offer what the host has $project'),
    offerToStart: () async => steps.add('offer to start'),
  );
}

typedef _Open = ({
  FakeBackend backend,
  _Machines machines,
  ShellModel shell,
  _StartWork starting,
  _Window window,
  WorkActions actions,
  List<String> steps,
});

Future<_Open> _open() async {
  final backend = FakeBackend(World.work)..nodeId = 'here';
  final settings = Settings(MemorySettingsStore());
  await settings.load();
  final machines = _Machines(settings, reach: (_) => backend, tunnels: FakeTunnels());
  await machines.of(machines.current).untilAsked();
  // The first read of the machine is over before a test changes what it answers.
  await pumpEventQueue();
  final steps = <String>[];
  final shell = ShellModel();
  final starting = _StartWork(steps);
  addTearDown(() {
    starting.dispose();
    shell.dispose();
    machines.dispose();
    settings.dispose();
  });
  return (
    backend: backend,
    machines: machines,
    shell: shell,
    starting: starting,
    window: _Window(steps),
    actions: WorkActions(machines: machines, shell: shell, starting: starting),
    steps: steps,
  );
}

const _tunnelled = Machine(
  name: 'box',
  socketPath: '/tmp/box.sock',
  host: 'box',
  remoteSocket: '/run/user/1000/porelo/porelod.sock',
);

Project _carried(String name) => Project.from(
  said(contract.Project.fromJson, <String, dynamic>{
    'name': name,
    'securityClass': 'guarded',
    'file': '',
    'carried': true,
  }),
);

Project _taken(String name, {List<String> repositories = const <String>[]}) => Project.from(
  said(contract.Project.fromJson, <String, dynamic>{
    'name': name,
    'securityClass': 'guarded',
    'file': '/srv/$name/project.yml',
    'repositories': <Map<String, dynamic>>[
      for (final each in repositories) <String, dynamic>{'name': each},
    ],
  }),
);

FleetModel _fleet(_Open o) => o.machines.watching(o.machines.current)!;

void main() {
  group('starting work from a machine page', () {
    Future<String?> start(_Open o, String project, {List<String>? started}) => o.actions.startFromTheMachinePage(
      'build',
      project,
      waitWhyNot: o.window.waitWhyNot,
      startWorkIn: (project) => (started ?? o.steps).add('start work in $project'),
    );

    test('a machine not watched yet is said, and nothing is read', () async {
      final o = await _open();
      final listed = o.backend.projectsListed;
      o.machines.unwatched = true;

      final why = await start(o, 'checkout');

      expect(why, 'build is not answering yet, as it is being opened, so work in checkout cannot start now.');
      expect(o.backend.projectsListed, listed);
      expect(o.steps, isEmpty);
    });

    // Harm: a start asked of a machine whose answer was never read again.
    test('the machine is read again first, and a project it lists only then starts', () async {
      final o = await _open();
      final listed = o.backend.projectsListed;
      o.backend.theProjectsItHas = <Project>[...o.backend.theProjectsItHas, _taken('fresh')];

      final why = await start(o, 'fresh');

      expect(why, isNull);
      expect(o.backend.projectsListed, greaterThan(listed));
      expect(o.steps, <String>['wait? this machine fresh', 'start work in fresh']);
    });

    test('a machine that stops answering when read again is said', () async {
      final o = await _open();
      o.backend.listingProjectsFails = const Disconnected('no daemon is listening');

      final why = await start(o, 'checkout');

      expect(why, 'build is not answering, so work in checkout cannot start from here now.');
      expect(o.steps, isEmpty);
    });

    test('a project the machine does not list is said with how to take it', () async {
      final o = await _open();

      final why = await start(o, 'ghost');

      expect(why, startsWith('build does not list ghost yet.'));
      expect(why, endsWith('porelo task prepare -p ghost --dry-run takes it.'));
      expect(o.steps, isEmpty);
    });

    // Harm: a project taken where its machine waits for the token, which refuses the start.
    test('a project its machine waits for the token for is said, and nothing is taken', () async {
      final o = await _open();
      o.backend.theProjectsItHas = <Project>[...o.backend.theProjectsItHas, _carried('shared')];
      o.window.waits = 'build waits for the token.';

      final why = await start(o, 'shared');

      expect(why, 'build waits for the token.');
      expect(o.backend.taken, isEmpty);
      expect(o.steps, <String>['wait? this machine shared']);
    });

    test('a carried project is taken before the start is handed on', () async {
      final o = await _open();
      o.backend.theProjectsItHas = <Project>[...o.backend.theProjectsItHas, _carried('shared')];
      final started = <String>[];

      final why = await start(o, 'shared', started: started);

      expect(why, isNull);
      expect(o.backend.taken, <String>['shared']);
      expect(started, <String>['start work in shared']);
    });

    test('a carried project that cannot be taken is said, and nothing starts', () async {
      final o = await _open();
      o.backend
        ..theProjectsItHas = <Project>[...o.backend.theProjectsItHas, _carried('shared')]
        ..takeAnswers = const TakenProject(words: 'the forge refused the token');

      final why = await start(o, 'shared');

      expect(why, 'shared could not be taken on this machine: the forge refused the token');
      expect(o.steps, <String>['wait? this machine shared']);
    });

    test('a project work cannot start in is said, and nothing starts', () async {
      final o = await _open();

      final why = await start(o, 'unrecorded');

      expect(why, 'unrecorded cannot start on build: unrecorded is not on this machine.');
      expect(o.steps, <String>['wait? this machine unrecorded']);
    });
  });

  group('starting work in a project', () {
    test('a machine not watched yet says the notes where every page shows them, and that nothing was done', () async {
      final o = await _open();
      o.machines.unwatched = true;

      await o.window.startWorkIn(o.actions, 'checkout', notes: <String>['A plugin said hello.', 'And bye.']);

      expect(o.steps, <String>['say A plugin said hello. And bye.', 'not watched']);
    });

    test('a machine not watched yet with no notes only says that nothing was done', () async {
      final o = await _open();
      o.machines.unwatched = true;

      await o.window.startWorkIn(o.actions, 'checkout');

      expect(o.steps, <String>['not watched']);
    });

    test('a known project is selected, gone to and opened in the form, which then asks', () async {
      final o = await _open();
      // The form opens at once: the machine is read again beside it, never before it.
      o.backend.projectsHeld = Completer<void>();
      addTearDown(() => o.backend.projectsHeld!.complete());

      await o.window.startWorkIn(o.actions, 'checkout');

      expect(o.steps, <String>[
        'wait? this machine checkout',
        'open checkout',
        'offer what the host has checkout',
        'offer to start',
      ]);
      expect(_fleet(o).selectedProject?.name, 'checkout');
      expect(o.shell.section, Section.project);
    });

    test('the notes are said first, and stay said as the form opens', () async {
      final o = await _open();

      await o.window.startWorkIn(o.actions, 'checkout', notes: <String>['A plugin said hello.']);

      expect(_fleet(o).status, 'A plugin said hello.');
      expect(o.steps, contains('offer to start'));
    });

    // Harm: a form opened on a project before the machine said what it is.
    test('a project not known yet is read from the machine before the form opens', () async {
      final o = await _open();
      o.backend.theProjectsItHas = <Project>[...o.backend.theProjectsItHas, _taken('fresh')];
      final held = o.backend.projectsHeld = Completer<void>();

      final starting = o.window.startWorkIn(o.actions, 'fresh');
      await pumpEventQueue();
      expect(o.steps, <String>['wait? this machine fresh']);
      held.complete();
      await starting;

      expect(o.steps, <String>[
        'wait? this machine fresh',
        'open fresh',
        'offer what the host has fresh',
        'offer to start',
      ]);
    });

    test('a repository the project does not name yet is read from the machine first, then chosen', () async {
      final o = await _open();
      o.backend.theProjectsItHas = <Project>[
        for (final each in o.backend.theProjectsItHas)
          if (each.name == 'checkout') _taken('checkout', repositories: <String>['api']) else each,
      ];
      final held = o.backend.projectsHeld = Completer<void>();

      final starting = o.window.startWorkIn(o.actions, 'checkout', repository: 'api');
      await pumpEventQueue();
      expect(o.steps, <String>['wait? this machine checkout']);
      held.complete();
      await starting;

      expect(o.steps, <String>[
        'wait? this machine checkout',
        'open checkout',
        'choose api',
        'offer what the host has checkout',
        'offer to start',
      ]);
    });

    test('work in Default opens the form without selecting a project or leaving the place', () async {
      final o = await _open();
      o.backend.theProjectsItHas = <Project>[...o.backend.theProjectsItHas, _taken(defaultProject)];
      await _fleet(o).refresh(quietly: true);

      await o.window.startWorkIn(o.actions, defaultProject, repository: 'api');

      expect(o.steps, <String>[
        'wait? this machine $defaultProject',
        'open $defaultProject',
        'choose api',
        'offer what the host has $defaultProject',
        'offer to start',
      ]);
      expect(_fleet(o).selectedProject?.name, isNot(defaultProject));
      expect(o.shell.section, Section.work);
    });

    test('a project its machine waits for the token for is said with the notes, and nothing is taken', () async {
      final o = await _open();
      o.backend.theProjectsItHas = <Project>[...o.backend.theProjectsItHas, _carried('shared')];
      await _fleet(o).refresh(quietly: true);
      o.window.waits = 'here waits for the token.';

      await o.window.startWorkIn(o.actions, 'shared', notes: <String>['A plugin said hello.']);

      expect(_fleet(o).status, 'here waits for the token. A plugin said hello.');
      expect(o.backend.taken, isEmpty);
      expect(o.steps, <String>['wait? this machine shared']);
    });

    test('a carried project is taken first, then opened in the form', () async {
      final o = await _open();
      o.backend.theProjectsItHas = <Project>[...o.backend.theProjectsItHas, _carried('shared')];
      await _fleet(o).refresh(quietly: true);

      await o.window.startWorkIn(o.actions, 'shared');

      expect(o.backend.taken, <String>['shared']);
      expect(o.steps, contains('open shared'));
    });

    test('a carried project that cannot be taken is said with the notes, and no form opens', () async {
      final o = await _open();
      o.backend
        ..theProjectsItHas = <Project>[...o.backend.theProjectsItHas, _carried('shared')]
        ..takeAnswers = const TakenProject(words: 'the forge refused the token');
      await _fleet(o).refresh(quietly: true);

      await o.window.startWorkIn(o.actions, 'shared', notes: <String>['A plugin said hello.']);

      expect(
        _fleet(o).status,
        'shared could not be taken on this machine: the forge refused the token A plugin said hello.',
      );
      expect(o.steps, <String>['wait? this machine shared']);
    });

    // Harm: a step run after the person left.
    test('nothing more once the window went while the project was taken', () async {
      final o = await _open();
      o.backend
        ..theProjectsItHas = <Project>[...o.backend.theProjectsItHas, _carried('shared')]
        ..takeAnswers = const TakenProject(words: 'the forge refused the token');
      await _fleet(o).refresh(quietly: true);
      o.window.goesAfter = 0;

      await o.window.startWorkIn(o.actions, 'shared');

      expect(o.backend.taken, <String>['shared']);
      expect(_fleet(o).status, isNot(contains('the forge refused the token')));
      expect(o.steps, <String>['wait? this machine shared']);
    });

    test('a project the machine does not list even when read again is said with the notes', () async {
      final o = await _open();

      await o.window.startWorkIn(o.actions, 'ghost', notes: <String>['A plugin said hello.']);

      expect(
        _fleet(o).status,
        'this machine does not list ghost, so work in it cannot start from here now. A plugin said hello.',
      );
      expect(o.steps, <String>['wait? this machine ghost']);
    });

    test('nothing more once the window went while the machine was read again', () async {
      final o = await _open();
      o.window.goesAfter = 1;

      await o.window.startWorkIn(o.actions, 'ghost');

      expect(_fleet(o).status, isNot(contains('does not list ghost')));
      expect(o.steps, <String>['wait? this machine ghost']);
    });
  });

  group('certifying a task again', () {
    final task = World.work.first;

    /// Has the command line answer [answer], recording each command line asked in [asked].
    List<List<String>> answering(Future<Ran> Function() answer) {
      final runner = certifyAgainRunner;
      addTearDown(() => certifyAgainRunner = runner);
      final asked = <List<String>>[];
      certifyAgainRunner = (program, arguments, {inDirectory, environment = const <String, String>{}, input}) {
        asked.add(<String>[program, ...arguments]);
        return answer();
      };
      return asked;
    }

    Future<void> certify(_Open o, Task task) => o.actions.certifyAgain(
      task,
      notWatchedYet: (machine) => o.steps.add('not watched ${machine.name}'),
      stillThere: o.window.stillThere,
    );

    test('a task certified is said once the machine was read again, quietly', () async {
      final o = await _open();
      final listed = o.backend.projectsListed;
      var listedWhenAsked = -1;
      final asked = answering(() async {
        listedWhenAsked = o.backend.projectsListed;
        return (code: 0, out: '', err: '');
      });

      await certify(o, task);

      expect(asked, <List<String>>[
        <String>['porelo', 'task', 'certify', 'shell', '--project', 'checkout'],
      ]);
      expect(listedWhenAsked, listed);
      expect(o.backend.projectsListed, greaterThan(listed));
      expect(_fleet(o).status, '${task.shown} is certified for another week.');
    });

    test('a machine not watched yet is said, and nothing is asked', () async {
      final o = await _open();
      final asked = answering(() async => (code: 0, out: '', err: ''));
      o.machines.unwatched = true;

      await certify(o, task);

      expect(asked, isEmpty);
      expect(o.steps, <String>['not watched this machine']);
    });

    // Harm: a task certified on the wrong machine, as the command line asks this computer's agent.
    test('a task of a tunnelled machine names its host, and one that names no project is never asked', () async {
      final o = await _open();
      await o.machines.add(_tunnelled);
      await o.machines.of(_tunnelled).untilAsked();
      o.machines.select(_tunnelled);
      final asked = answering(() async => (code: 0, out: '', err: ''));

      await certify(o, task);
      final named = Task.from(
        said(contract.Task.fromJson, <String, dynamic>{'name': 'porelo-loose', 'task': 'loose', 'running': true}),
      );
      await certify(o, named);

      expect(asked, <List<String>>[
        <String>['porelo-client', 'task', 'certify', 'shell', '--host', 'box', '--project', 'checkout'],
      ]);
      expect(_fleet(o).status, 'porelo-loose names no project, so nothing here can certify it on box.');
    });

    // Harm: Porelo takes a host only with the person's login on it, so a task there is never certified again.
    test("a task on a machine from a host card names the card's login and name", () async {
      final o = await _open();
      const key = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB';
      final carded = Machine.fromHostCard(
        HostCardSsh(name: 'build', address: '203.0.113.7', sshPort: 22, hostKey: key, login: 'pat', publicKey: key),
        socketPath: '/unused',
      );
      await o.machines.add(carded);
      await o.machines.of(carded).untilAsked();
      o.machines.select(carded);
      final asked = answering(() async => (code: 0, out: '', err: ''));

      await certify(o, task);

      expect(asked, <List<String>>[
        <String>['porelo-client', 'task', 'certify', 'shell', '--host', 'pat@build', '--project', 'checkout'],
      ]);
    });

    test('a refusal of the command line is said with its words', () async {
      final o = await _open();
      answering(() async => (code: 1, out: 'out', err: 'the certificate is held'));

      await certify(o, task);

      expect(_fleet(o).status, '${task.shown} was not certified: the certificate is held\nout');
    });

    test('a refusal without words is said with its exit code', () async {
      final o = await _open();
      answering(() async => (code: 3, out: '', err: ''));

      await certify(o, task);

      expect(_fleet(o).status, '${task.shown} was not certified: porelo ended with 3');
    });

    test('a command line that cannot be started is said', () async {
      final o = await _open();
      answering(() async => throw const ProcessException('porelo', <String>[]));

      await certify(o, task);

      expect(_fleet(o).status, "Porelo's command line could not be started here, so ${task.shown} was not certified.");
    });

    test('a refusal of the workspace is said with its own words', () async {
      final o = await _open();
      answering(() async => throw const WorkspaceRefused('porelo gave no answer.'));

      await certify(o, task);

      expect(_fleet(o).status, 'porelo gave no answer.');
    });

    test('a machine that refuses to be read again still has the answer said', () async {
      final o = await _open();
      answering(() async => (code: 0, out: '', err: ''));
      o.backend.listingProjectsFails = const DaemonRefusal('Refused');

      await certify(o, task);

      expect(_fleet(o).status, '${task.shown} is certified for another week.');
    });

    test('a machine too old to be read again still has the answer said', () async {
      final o = await _open();
      answering(() async => (code: 0, out: '', err: ''));
      o.backend.listingProjectsFails = const FeatureNotSupported('Projects');

      await certify(o, task);

      expect(_fleet(o).status, '${task.shown} is certified for another week.');
    });

    // Harm: a step run after the person left.
    test('nothing is read or said once the window went while the command line ran', () async {
      final o = await _open();
      answering(() async => (code: 0, out: '', err: ''));
      final listed = o.backend.projectsListed;
      o.window.goesAfter = 0;

      await certify(o, task);

      expect(o.backend.projectsListed, listed);
      expect(_fleet(o).status, isNot(contains('certified')));
    });

    test('nothing is said once the window went while the machine was read again', () async {
      final o = await _open();
      answering(() async => (code: 0, out: '', err: ''));
      final listed = o.backend.projectsListed;
      o.window.goesAfter = 1;

      await certify(o, task);

      expect(o.backend.projectsListed, greaterThan(listed));
      expect(_fleet(o).status, isNot(contains('certified')));
    });
  });
}
