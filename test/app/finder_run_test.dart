import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/app/commands/command.dart';
import 'package:porelo_frontend/src/app/finder_run.dart';
import 'package:porelo_frontend/src/app/host_runs.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';

import '../features/support/world.dart';

class _Window {
  final settings = Settings(MemorySettingsStore());
  final shell = ShellModel();
  late final machines = Machines(
    settings,
    reach: (machine) => FakeBackend(World.work)..nodeId = machine.name,
    tunnels: FakeTunnels(),
  );
  late final hosts = HostRuns(machines);
  final offered = <Command>[];
  final steps = <String>[];
  final choice = Completer<Command?>();
  bool open = true;
  bool agrees = true;
  Machine? owner;
  void Function()? resume;

  late final finder = FinderRun(
    machines: machines,
    shell: shell,
    hostRuns: hosts,
    machinePlaceOwner: () => owner,
    organization: () => 'team',
    commands: () => offered,
    ask: (commands) {
      expect(commands, same(offered));
      steps.add('ask');
      return choice.future;
    },
    beforeNavigation: (destination, goOn, {block}) {
      steps.add('before ${destination.name}');
      resume = goOn;
      return agrees;
    },
    open: () => open,
  );

  Command command(Home home) =>
      Command(id: 'inspect', label: 'Inspect', group: 'team', home: home, run: () => steps.add('run'));

  Future<void> choose(Command? command) async {
    if (command != null) offered.add(command);
    final finding = finder.openFinder();
    choice.complete(command);
    await finding;
  }

  void dispose() {
    hosts.dispose();
    machines.dispose();
    shell.dispose();
    settings.dispose();
  }
}

Future<_Window> _open() async {
  final window = _Window();
  await window.settings.load();
  await window.machines.of(window.machines.current).untilAsked();
  await Future<void>(() {});
  addTearDown(window.dispose);
  return window;
}

void main() {
  // Harm: a command with no home is lost instead of being carried out.
  test('a command without a single place runs immediately', () async {
    final window = await _open();
    final at = window.shell.place;
    await window.choose(window.command(Home.none));
    expect(window.steps, <String>['ask', 'run']);
    expect(window.shell.place, same(at));
    expect(window.shell.highlight, isNull);
  });

  // Harm: finder navigation discards unsaved work before its block agrees.
  test('a refused navigation stays put until the block resumes it', () async {
    final window = await _open();
    window.agrees = false;
    final at = window.shell.place;
    await window.choose(window.command(Home.machineTitle));
    expect(window.steps, <String>['ask', 'before machine']);
    expect(window.shell.place, same(at));
    expect(window.shell.highlight, isNull);
    window.agrees = true;
    window.resume!();
    expect(window.shell.place.machine, window.machines.current);
    expect(window.shell.section, Section.machine);
    expect(window.shell.highlight, 'inspect');
    expect(window.steps, <String>['ask', 'before machine', 'before machine']);
  });

  // Harm: finding a command hides its branch again or runs an action meant only to be shown.
  test('an organization branch is unfolded once and its command is shown on the item', () async {
    final window = await _open();
    final command = window.command(Home.organizationRow);
    await window.choose(command);
    final key = window.shell.place.key;
    expect(window.shell.place.organization, 'team');
    expect(window.shell.foldedOpen, contains(key));
    expect(window.shell.highlight, command.id);
    window.resume!();
    expect(window.shell.foldedOpen, contains(key));
    expect(window.steps, <String>['ask', 'before organization', 'before organization']);
  });

  // Harm: an action runs from the finder instead of being shown in its proper section.
  test('a command with a section is highlighted there', () async {
    final window = await _open();
    await window.choose(window.command(Home.tileMenu));
    expect(window.shell.section, Section.work);
    expect(window.shell.highlight, 'inspect');
    expect(window.steps, <String>['ask']);
  });

  // Harm: canceling the finder still runs or navigates to a command.
  test('a canceled choice leaves the shell alone', () async {
    final window = await _open();
    final at = window.shell.place;
    await window.choose(null);
    expect(window.shell.place, same(at));
    expect(window.shell.highlight, isNull);
    expect(window.steps, <String>['ask']);
  });

  // Harm: a finder answer acts after the window has closed.
  test('a window closed during the choice acts on no command', () async {
    final window = await _open();
    final at = window.shell.place;
    final finding = window.finder.openFinder();
    window.open = false;
    window.choice.complete(window.command(Home.machineTitle));
    await finding;
    expect(window.shell.place, same(at));
    expect(window.shell.highlight, isNull);
    expect(window.steps, <String>['ask']);
  });

  // Harm: a choice lands on a machine selected while the finder was still asking.
  test('the place owner captured before the choice wins over the current machine', () async {
    final window = await _open();
    const owner = Machine(name: 'source', socketPath: '/tmp/source.sock');
    const other = Machine(name: 'other', socketPath: '/tmp/other.sock');
    await window.machines.add(other);
    await window.machines.of(other).untilAsked();
    await Future<void>(() {});
    window.owner = owner;
    final finding = window.finder.openFinder();
    window.owner = null;
    window.machines.select(other);
    window.choice.complete(window.command(Home.machineTitle));
    await finding;
    expect(window.shell.place.machine, owner);
    expect(window.shell.place.machine, isNot(window.machines.current));
    expect(window.steps, <String>['ask', 'before machine']);
  });

  // Harm: the environment of another project, or on another machine, is built because the selection moved meanwhile.
  test("a project's command not on its own page is shown on the machine it was found for", () async {
    final window = await _open();
    final here = window.machines.current;
    window.machines.watching(here)!.selectProject('checkout');
    const other = Machine(name: 'other', socketPath: '/tmp/other.sock');
    await window.machines.add(other);
    await window.machines.of(other).untilAsked();
    window.machines.of(other).selectProject('billing');
    final finding = window.finder.openFinder();
    window.machines.select(other);
    window.choice.complete(
      Command(id: 'project.prepare', label: 'Build', group: 'Project', home: Home.projectMenu, run: () {}),
    );
    await finding;
    expect(window.shell.itemMachine, here);
    expect(window.shell.itemProject, 'checkout');
    expect(window.shell.place.machineSection, MachineSection.projects);
    expect(window.shell.highlight, 'project.prepare');
  });
}
