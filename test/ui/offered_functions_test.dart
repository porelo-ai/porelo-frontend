import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/ui/agents_view.dart';
import 'package:porelo_frontend/src/ui/authentication_view.dart';
import 'package:porelo_frontend/src/ui/command_menu.dart';
import 'package:porelo_frontend/src/ui/emergency_stop_view.dart';
import 'package:porelo_frontend/src/ui/log_view.dart';
import 'package:porelo_frontend/src/ui/shell/app_bar.dart';
import 'package:porelo_mock/mock_contracts.dart';

import '../features/step/the_project_has_the_repositories.dart';
import '../features/support/tiles.dart';
import '../features/support/world.dart';
import '../support/capabilities.dart';

const _second = Machine(name: 'elsewhere', socketPath: '/unused');

/// What is gone from a machine that lacks one function: its pages, and the actions of the machine, of the project
/// chosen and of the work chosen. Written out, never read from the window's own map.
const _gone = <String, ({Set<MachineSection> pages, Set<String> actions})>{
  'Vault': (
    pages: {MachineSection.credentials},
    actions: {
      'vault.show',
      'vault.make',
      'vault.passphrase',
      'vault.enroll',
      'vault.open',
      'vault.shut',
      'machine.connections',
      'machine.destinations',
    },
  ),
  'Machine': (
    pages: {MachineSection.health, MachineSection.installation},
    actions: {'machine.doctor', 'vault.enroll', 'vault.open'},
  ),
  'Agents': (pages: {}, actions: {'machine.providers'}),
  'Gate': (pages: {}, actions: {'gate.open', 'project.startAgents', 'project.forge'}),
  'Egress': (pages: {}, actions: {'egress.open', 'work.widen', 'work.narrow', 'work.enforcement'}),
  'Projects': (
    pages: {},
    actions: {'project.sync', 'project.backups', 'project.default', 'project.clear', 'project.delete', 'machine.clear'},
  ),
  'TaskCare': (
    pages: {},
    actions: {'machine.panic', 'machine.letRunOn', 'project.prepare', 'work.refresh', 'work.label'},
  ),
  'TaskFiles': (pages: {}, actions: {'work.handIn', 'work.takeBack'}),
  'Messaging': (pages: {}, actions: {'work.tell', 'work.talk'}),
  'TaskCertificates': (pages: {}, actions: {'work.certifyAgain'}),
  'TaskHistory': (pages: {}, actions: {}),
  'TaskReports': (pages: {}, actions: {}),
  'Events': (pages: {}, actions: {}),
};

/// Every function a machine can offer beside the core.
Set<String> get _functions => {...contractsServed.keys}..remove('TaskControl');

ServiceInfo _offering(Set<String> functions) => ServiceInfo(
  product: 'Porelo',
  version: '0.1.0-mock',
  vendor: 'fuin.org',
  contracts: const ['TaskControl'],
  capabilities: ContractCapabilities(
    functions: {'TaskControl', ...functions},
    protections: offersEverything.protections,
  ),
);

Future<void> _start(WidgetTester tester, {Set<String>? offering}) async {
  await World.startBackend(World.work);
  if (offering != null) World.backend.whatItIs = _offering(offering);
  await World.startApp(tester);
}

/// The machine under test says anew what it offers.
Future<void> _nowOffers(WidgetTester tester, Set<String> functions) async {
  World.backend.whatItIs = _offering(functions);
  await World.fleet.connect();
  await World.settle(tester);
}

Future<void> _choose(WidgetTester tester, {String project = 'checkout', String task = 'porelo-checkout-shell'}) async {
  World.fleet
    ..selectProject(project)
    ..selectTask(task);
  await World.settle(tester);
}

/// The pages the tree lists under [machine].
Set<MachineSection> _pagesOf(String machine) => {
  for (final section in MachineSection.values)
    if (find.byKey(Key('rail ${ShellPlace.machineKey(machine)} ${section.name}')).evaluate().isNotEmpty) section,
};

/// What the finder, the keyboard and the title bar offer.
Set<String> _actions(WidgetTester tester) => {
  for (final command in tester.widget<ShellAppBar>(find.byType(ShellAppBar)).commands) command.id,
};

Set<String> _menu(WidgetTester tester, String key) => {
  for (final command in tester.widget<CommandMenu>(find.byKey(Key(key))).commands)
    if (command.visible) command.id,
};

Future<void> _openTree(WidgetTester tester, String machine) async {
  await toTheMachines(tester);
  await World.tapInView(tester, 'rail ${ShellPlace.machineKey(machine)}');
}

Future<void> _openTask(WidgetTester tester, {String task = 'porelo-checkout-shell'}) async {
  await _choose(tester, task: task);
  await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
  await tester.sendKeyEvent(LogicalKeyboardKey.enter);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
  await World.settle(tester);
}

/// A window that shows a task's page whole: what is below the edge of a list is not drawn.
void _tall(WidgetTester tester) => tester.view.physicalSize = const Size(1280, 3000);

void main() {
  test('every function a machine can offer has what is gone without it', () {
    expect(_gone.keys.toSet(), _functions);
  });

  // Harm: a person opens a page or presses an action the machine cannot serve, and reads a refusal.
  testWidgets('a machine that offers the core alone has the pages of the core alone', (tester) async {
    await _start(tester, offering: const {});
    final machine = World.machines.current.name;
    await _openTree(tester, machine);
    expect(_pagesOf(machine), {MachineSection.tasks, MachineSection.projects, MachineSection.agents});
    await _choose(tester);
    expect(_actions(tester).intersection({for (final each in _gone.values) ...each.actions}), isEmpty);
    expect(_actions(tester), containsAll(['work.stop', 'work.remove', 'work.log', 'work.check', 'agents.show']));
  });

  for (final function in _gone.keys) {
    // Harm: one missing function takes other pages and actions with it, or leaves its own standing.
    testWidgets('without $function exactly its pages and actions are gone', (tester) async {
      await _start(tester);
      final machine = World.machines.current.name;
      await _openTree(tester, machine);
      await _choose(tester);
      final (pages, actions) = (_pagesOf(machine), _actions(tester));
      expect(pages, containsAll(_gone[function]!.pages));
      expect(actions, containsAll(_gone[function]!.actions));
      await _nowOffers(tester, _functions..remove(function));
      await _choose(tester);
      expect(pages.difference(_pagesOf(machine)), _gone[function]!.pages);
      expect(actions.difference(_actions(tester)), _gone[function]!.actions);
      await _nowOffers(tester, _functions);
      await _choose(tester);
      expect(_pagesOf(machine), pages, reason: 'offered again, it is there again');
      expect(_actions(tester), actions, reason: 'offered again, it is there again');
    });
  }

  // Harm: two machines are on screen, and the one chosen decides what the other one is said to have.
  testWidgets('each machine has its own pages, whichever is current', (tester) async {
    await _start(tester);
    final first = World.machines.current;
    World.elsewhere.whatItIs = _offering(_functions..removeAll(['Vault', 'TaskCare']));
    await World.machines.add(_second);
    World.machines.select(first);
    await _openTree(tester, _second.name);
    World.machines.select(first);
    await World.settle(tester);
    expect(_pagesOf(_second.name), isNot(contains(MachineSection.credentials)));
    expect(_actions(tester), isNot(contains('machine.panic')), reason: "the open page's machine cannot be stopped");
    expect(_actions(tester), isNot(contains('vault.show')));
    await World.tapInView(tester, 'rail ${ShellPlace.machineKey(first.name)}');
    expect(_pagesOf(first.name), contains(MachineSection.credentials));
    expect(_actions(tester), containsAll(['machine.panic', 'vault.show']));
  });

  // Harm: a window that kept the place of a page that is gone shows an empty page or a refusal.
  testWidgets("a kept place whose page is gone opens the machine's page", (tester) async {
    await _start(tester, offering: _functions..remove('Vault'));
    final machine = World.machines.current;
    World.backend.storeAsked.clear();
    World.shell.choosePlace(ShellPlace(Section.machine, machine: machine, machineSection: MachineSection.credentials));
    await World.settle(tester);
    expect(find.byKey(ValueKey('machine-page ${machine.name}')), findsOneWidget);
    expect(find.byKey(const Key('vault-block')), findsNothing);
    expect(find.byKey(const ValueKey('machine-figure credentials')), findsNothing);
    expect(tester.widget<Text>(find.byKey(const Key('app-title'))).data, machine.name);
  });

  // Harm: a vault is said to have no device that opens it, where the machine was never asked for them.
  testWidgets('without Machine the vault says nothing of the devices that open it', (tester) async {
    await _start(tester, offering: _functions..remove('Machine'));
    World.shell.choosePlace(
      ShellPlace(Section.machine, machine: World.machines.current, machineSection: MachineSection.credentials),
    );
    await World.settle(tester);
    expect(find.byKey(const Key('vault-block')), findsOneWidget);
    expect(find.textContaining('Devices that open it', skipOffstage: false), findsNothing);
    await _nowOffers(tester, _functions);
    expect(find.textContaining('Devices that open it', skipOffstage: false), findsOneWidget);
  });

  // Harm: the page is said to be gone while the machine answers no more and never said it lacks it.
  testWidgets('a page goes away while it is open, and the machine says so by itself', (tester) async {
    await _start(tester);
    final machine = World.machines.current;
    World.shell.choosePlace(ShellPlace(Section.machine, machine: machine, machineSection: MachineSection.credentials));
    await World.settle(tester);
    expect(find.byKey(const Key('vault-block')), findsOneWidget);
    await _nowOffers(tester, _functions..remove('Vault'));
    expect(find.byKey(const Key('vault-block')), findsNothing);
    expect(find.byKey(ValueKey('machine-page ${machine.name}')), findsOneWidget);
  });

  // Harm: the list of agents is lost with the providers, though the core gives it.
  testWidgets('without Agents the page keeps the list of agents and leaves the providers out', (tester) async {
    await _start(tester, offering: _functions..remove('Agents'));
    World.shell.choosePlace(
      ShellPlace(Section.machine, machine: World.machines.current, machineSection: MachineSection.agents),
    );
    await World.settle(tester);
    expect(find.byType(AgentsView), findsOneWidget);
    expect(find.byType(AuthenticationView), findsNothing);
  });

  // Harm: a person presses the gate or the backups of a project on a machine that has neither.
  testWidgets("a project's page has the rows and words of what its machine offers", (tester) async {
    await _start(tester);
    await theProjectHasTheRepositories(tester, 'checkout', 'checkout, payments-api');
    await _choose(tester);
    World.shell.goTo(Section.project);
    await World.settle(tester);
    const rows = {'sync payments-api', 'backups payments-api', 'reach payments-api', 'opens payments-api'};
    expect(_menu(tester, 'repository-menu payments-api'), containsAll({...rows, 'start-in payments-api'}));
    await _nowOffers(tester, const {});
    expect(_menu(tester, 'repository-menu payments-api').intersection(rows), {'opens payments-api'});
    // Without a gate a task takes no repository: started here, it would come up in an empty folder.
    expect(_menu(tester, 'repository-menu payments-api'), isNot(contains('start-in payments-api')));
    expect(tester.widget<ListTile>(find.byKey(const Key('repository payments-api'))).onTap, isNull);
    expect(_menu(tester, 'project-menu').intersection({for (final each in _gone.values) ...each.actions}), isEmpty);
    final facts = find.byKey(const Key('project-facts'));
    expect(
      facts.evaluate().isEmpty ? '' : tester.widget<Text>(facts).data,
      isNot(contains('environment')),
      reason: 'a machine that prepares no environment says nothing of one',
    );
  });

  // Harm: every project of a machine that prepares no environment is said to lack one.
  testWidgets('the projects say nothing of an environment where the machine prepares none', (tester) async {
    await _start(tester);
    World.backend.theProjectsItHas = [...World.backend.theProjectsItHas, const Project.named('fresh')];
    await World.fleet.refresh();
    World.shell.goTo(Section.projects);
    await World.settle(tester);
    final said = find.textContaining('Environment not prepared', skipOffstage: false);
    expect(said, findsWidgets);
    await _nowOffers(tester, _functions..remove('TaskCare'));
    expect(said, findsNothing);
  });

  // Harm: default stands on a machine that holds none, and its page can do nothing.
  testWidgets('default is listed without Projects only where the machine lists it', (tester) async {
    await _start(tester, offering: _functions..remove('Projects'));
    final machine = World.machines.current;
    expect(projectsOnMachine(World.machines, machine).map((each) => each.name), isNot(contains(defaultProject)));
    World.shell.goTo(Section.projects);
    await World.settle(tester);
    expect(find.byKey(ValueKey('project ${machine.name}/$defaultProject')), findsNothing);
    World.backend.theProjectsItHas = [...World.backend.theProjectsItHas, const Project.named(defaultProject)];
    await World.fleet.refresh();
    await World.settle(tester);
    expect(projectsOnMachine(World.machines, machine).map((each) => each.name), contains(defaultProject));
    World.shell.openProject(machine, defaultProject);
    await World.settle(tester);
    expect(tester.takeException(), isNull);
    expect(_actions(tester), isNot(contains('project.default')));
  });

  // Harm: the task's page says nothing waits at the gate, or that nothing was handed in, where neither can be known.
  testWidgets("a task's page has the lines of what its machine offers", (tester) async {
    await _start(tester);
    _tall(tester);
    await _openTask(tester);
    expect(find.text('At the gate'), findsOneWidget);
    expect(find.text('Egress'), findsOneWidget);
    await _nowOffers(tester, const {});
    await _openTask(tester);
    expect(find.byTooltip('Close (Esc)'), findsOneWidget, reason: 'the page is there');
    for (final line in ['At the gate', 'Never pushed', 'Handed in', 'Hand-in record', 'Drafts', 'Egress']) {
      expect(find.text(line), findsNothing, reason: line);
    }
  });

  // Harm: a warning of a lost gate stands on every task of a machine that has none.
  testWidgets('no lost gate is reported where the machine has none', (tester) async {
    await _start(tester);
    _tall(tester);
    Future<Finder> warning() async {
      await _choose(tester, project: 'billing', task: 'porelo-billing-audit');
      World.shell.openDetail();
      await World.settle(tester);
      return find.textContaining('up with no helpers alive', skipOffstage: false);
    }

    expect(await warning(), findsOneWidget);
    await _nowOffers(tester, const {});
    expect(await warning(), findsNothing);
  });

  // Harm: an unfolded row asks for figures and reports the machine does not have, or names a gate it lacks.
  testWidgets('an unfolded row has the facts of what its machine offers', (tester) async {
    await _start(tester, offering: const {});
    await toThePlace(tester, 'work');
    final name = '${World.machines.current.name}/porelo-checkout-shell';
    await World.tapInView(tester, 'tile-fold porelo-checkout-shell');
    expect(find.byKey(const ValueKey('tile-fact way')), findsWidgets, reason: '$name is unfolded');
    expect(find.byKey(const ValueKey('tile-fact tokens')), findsNothing);
    expect(find.byKey(const ValueKey('tile-fact gate')), findsNothing);
    expect(find.byKey(const Key('tile-reports')), findsNothing);
    expect(find.byKey(const Key('tile-image-settings')), findsNothing);
    expect(World.backend.usageAsked, isEmpty);
  });

  // Harm: reading a log ends at an empty list of logs, as the machine lists none.
  testWidgets("without TaskHistory a task's log is opened straight away", (tester) async {
    await _start(tester, offering: _functions..remove('TaskHistory'));
    await _choose(tester);
    final command = tester
        .widget<ShellAppBar>(find.byType(ShellAppBar))
        .commands
        .singleWhere((each) => each.id == 'work.log');
    command.run();
    await World.settle(tester);
    expect(find.byType(Dialog), findsNothing, reason: 'there is nothing to choose from');
    expect(find.byType(LogView), findsOneWidget);
    expect(World.backend.tailsAsked.last.log, taskLog);
    expect(World.backend.logBeforeAsked, isEmpty);
  });

  // Harm: a machine left running after "everything everywhere" was stopped, without a word.
  testWidgets('stopping everything everywhere names a machine it does not stop, and why', (tester) async {
    await _start(tester);
    World.elsewhere.whatItIs = _offering(_functions..remove('TaskCare'));
    await World.machines.add(_second);
    await World.settle(tester);
    await World.tapInView(tester, 'stop-everywhere-bar');
    String said() => tester.widget<Text>(find.byKey(const ValueKey('everywhere elsewhere'))).textSpan!.toPlainText();
    expect(said(), 'elsewhere: not stopped this way. Its Porelo does not offer stopping everything.');
    await World.tapInView(tester, 'stop-everywhere-now');
    expect(said(), 'elsewhere: not stopped this way. Its Porelo does not offer stopping everything.');
    expect(World.backend.panics, [true, false]);
    expect(World.elsewhere.panics, isEmpty);
  });

  // Harm: a button that promises to stop everything stops nothing.
  testWidgets('no stop is offered where no machine can be stopped this way', (tester) async {
    await _start(tester, offering: const {});
    await World.tapInView(tester, 'stop-everywhere-bar');
    expect(find.textContaining('not stopped this way'), findsOneWidget);
    expect(find.byKey(const Key('stop-everywhere-now')), findsNothing);
    expect(World.backend.panics, isEmpty);
    expect(find.byType(EmergencyStopDialog), findsNothing);
  });
}
