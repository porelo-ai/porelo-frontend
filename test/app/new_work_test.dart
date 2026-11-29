import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_model.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/new_work.dart';
import 'package:porelo_frontend/src/app/settings.dart';

import '../features/support/world.dart';

const _other = Machine(name: 'other', socketPath: '/tmp/other.sock');

/// A project as the machine lists it, taken and with a file.
Project _project(String name) =>
    Project.from(<String, dynamic>{'name': name, 'securityClass': 'guarded', 'file': '/srv/$name/project.yml'});

typedef _Open = ({FakeBackend backend, Machines machines, Machine here});

/// One machine watched over a [FakeBackend], listing [projects] where given; with [other] a second machine that
/// answers too. [absent] makes the machine answer nothing.
Future<_Open> _open({List<Project>? projects, bool other = false, bool absent = false}) async {
  final backend = FakeBackend(World.work)..nodeId = 'here';
  if (projects != null) backend.theProjectsItHas = projects;
  if (absent) backend.absent = const VarlinkDisconnected('no daemon is listening');
  final settings = Settings(MemorySettingsStore());
  await settings.load();
  final machines = Machines(settings, reach: (_) => backend, tunnels: FakeTunnels());
  final here = machines.current;
  await machines.of(here).untilAsked();
  if (other) {
    await machines.add(_other);
    await machines.of(_other).untilAsked();
  }
  await pumpEventQueue();
  addTearDown(() {
    machines.dispose();
    settings.dispose();
  });
  return (backend: backend, machines: machines, here: here);
}

/// The window's side of new work, recording each question and step in [log] and answering as the test set it.
class _Window {
  _Window({this.where, List<String?> projects = const <String?>[], this.changesProject = false})
    : _projects = List<String?>.of(projects);

  final log = <String>[];

  /// The machine chosen where one is asked.
  final Machine? where;

  /// The project chosen at each project question, in turn.
  final List<String?> _projects;

  /// Whether the form asks for another project the first time it opens with one known.
  bool changesProject;

  /// The projects that take no work.
  Set<String> noWork = <String>{};

  bool there = true;

  /// Called at each question, before it answers: a test closes the window there.
  void Function()? onAsk;

  Future<void> start(NewWork work, {Machine? on}) => work.start(
    on: on,
    askWhere: (answering) async {
      log.add('where among ${answering.map((machine) => machine.name).join(',')}');
      onAsk?.call();
      return where;
    },
    askWhichProject: (machine, projects) async {
      log.add('which project on ${machine.name} among ${projects.map((project) => project.name).join(',')}');
      onAsk?.call();
      return _projects.removeAt(0);
    },
    takesNoWork: (machine, project) => noWork.contains(project),
    notWatchedYet: (machine) => log.add('not watched ${machine.name}'),
    startInDefault: () async => log.add('start in default'),
    startWork: ({onChangeProject}) async {
      log.add(onChangeProject == null ? 'start work' : 'start work with a way to another project');
      if (onChangeProject != null && changesProject) {
        changesProject = false;
        onChangeProject();
      }
    },
    stillThere: () => there,
  );
}

FleetModel _fleet(_Open o, Machine machine) => o.machines.of(machine);

void main() {
  test('no machine answering asks nothing and starts nothing', () async {
    final o = await _open(absent: true);
    final window = _Window();

    await window.start(NewWork(o.machines));

    expect(o.machines.watching(o.here)?.reachability, isNot(Reachability.connected));
    expect(window.log, isEmpty);
  });

  test('the one machine answering is taken without asking where, and the project is asked there', () async {
    final o = await _open();
    final window = _Window(projects: <String>['checkout']);

    await window.start(NewWork(o.machines));

    expect(window.log, <String>['which project on ${o.here.name} among billing,checkout', 'start work']);
    expect(_fleet(o, o.here).selectedProject?.name, 'checkout');
  });

  test('several machines answering are asked about, and the one chosen is selected', () async {
    final o = await _open(other: true);
    final window = _Window(where: _other, projects: <String>['billing']);

    await window.start(NewWork(o.machines));

    expect(window.log, <String>[
      'where among ${o.here.name},other',
      'which project on other among billing,checkout',
      'start work',
    ]);
    expect(o.machines.current.name, 'other');
    expect(_fleet(o, _other).selectedProject?.name, 'billing');
  });

  test('a machine question put away does nothing more', () async {
    final o = await _open(other: true);
    final window = _Window();

    await window.start(NewWork(o.machines));

    expect(window.log, <String>['where among ${o.here.name},other']);
    expect(o.machines.current.name, o.here.name);
  });

  // Harm: a machine selected and a form opened in a window the person closed.
  test('a window gone after the machine was asked does nothing more', () async {
    final o = await _open(other: true);
    final window = _Window(where: _other, projects: <String>['billing']);
    window.onAsk = () => window.there = false;

    await window.start(NewWork(o.machines));

    expect(window.log, <String>['where among ${o.here.name},other']);
    expect(o.machines.current.name, o.here.name, reason: 'the machine chosen is not selected');
  });

  test('a window gone after the project was asked starts nothing', () async {
    final o = await _open();
    final window = _Window(projects: <String>['checkout']);
    window.onAsk = () => window.there = false;

    await window.start(NewWork(o.machines));

    expect(window.log, <String>['which project on ${o.here.name} among billing,checkout']);
    expect(_fleet(o, o.here).selectedProject, isNull);
  });

  test('asked on a machine with one project besides Default, that project is known and not asked', () async {
    final o = await _open(projects: <Project>[_project(defaultProject), _project('checkout')]);
    final window = _Window();

    await window.start(NewWork(o.machines), on: o.here);

    expect(window.log, <String>['start work with a way to another project']);
    expect(_fleet(o, o.here).selectedProject?.name, 'checkout');
  });

  test('not asked on a machine, its one project besides Default is still asked', () async {
    final o = await _open(projects: <Project>[_project(defaultProject), _project('checkout')]);
    final window = _Window(projects: <String>['checkout']);

    await window.start(NewWork(o.machines));

    expect(window.log, <String>['which project on ${o.here.name} among checkout', 'start work']);
  });

  test('Default chosen starts in Default, and no project is selected', () async {
    final o = await _open();
    final window = _Window(projects: <String>[defaultProject]);

    await window.start(NewWork(o.machines));

    expect(window.log, <String>['which project on ${o.here.name} among billing,checkout', 'start in default']);
    expect(_fleet(o, o.here).selectedProject, isNull);
  });

  test('a machine with no project besides Default starts in Default without asking', () async {
    final o = await _open(projects: <Project>[_project(defaultProject)]);
    final window = _Window();

    await window.start(NewWork(o.machines), on: o.here);

    expect(window.log, <String>['start in default']);
  });

  // Harm: work started in a project its machine waits for the token of, which takes none there.
  test('a project that takes no work is not offered', () async {
    final o = await _open();
    final window = _Window(projects: <String>['checkout'])..noWork = <String>{'billing'};

    await window.start(NewWork(o.machines));

    expect(window.log, <String>['which project on ${o.here.name} among checkout', 'start work']);
  });

  test('a project that takes no work leaves the one other known on the machine asked on', () async {
    final o = await _open();
    final window = _Window()..noWork = <String>{'billing'};

    await window.start(NewWork(o.machines), on: o.here);

    expect(window.log, <String>['start work with a way to another project']);
    expect(_fleet(o, o.here).selectedProject?.name, 'checkout');
  });

  test('asking for another project from the form asks again with the project question', () async {
    final o = await _open(projects: <Project>[_project(defaultProject), _project('checkout')]);
    final window = _Window(projects: <String>[defaultProject], changesProject: true);

    await window.start(NewWork(o.machines), on: o.here);

    expect(window.log, <String>[
      'start work with a way to another project',
      'which project on ${o.here.name} among checkout',
      'start in default',
    ]);
  });

  test('asking for another project after the window went asks nothing again', () async {
    final o = await _open(projects: <Project>[_project(defaultProject), _project('checkout')]);
    final window = _Window(changesProject: true);
    final work = NewWork(o.machines);

    await work.start(
      on: o.here,
      askWhere: (_) async => null,
      askWhichProject: (machine, projects) async {
        window.log.add('which project');
        return null;
      },
      takesNoWork: (_, _) => false,
      notWatchedYet: (_) {},
      startInDefault: () async {},
      startWork: ({onChangeProject}) async {
        window.log.add('start work');
        onChangeProject?.call();
        window.there = false;
      },
      stillThere: () => window.there,
    );

    expect(window.log, <String>['start work']);
  });
}
