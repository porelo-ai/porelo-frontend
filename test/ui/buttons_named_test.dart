import 'dart:ui' show Tristate;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';

import '../features/step/i_open_the_command_finder.dart';
import '../features/support/world.dart';
import '../support/forge_accounts.dart';
import '../support/organization_fixtures.dart';
import '../support/sent_semantics.dart';

void main() {
  // Harm: a person with a screen reader cannot tell the window's buttons apart, the one that stops everything among
  // them, or is told that a control can be used while it cannot.
  testWidgets('every button of the window is sent with its name and whether it can be used', (tester) async {
    await World.startBackend(World.work);
    World.backend.theRecords = [accountAt('https://github.com/')];
    final view = organizationFor('olive');
    await World.startApp(tester, organizationSource: FixtureOrganization(view));
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await World.settle(tester);
    final machine = World.machines.current;
    final wrong = <String>[];

    void look(String place) => wrong.addAll([
      for (final each in tester.namelessButtons) '$place, without a name: $each',
      for (final each in tester.wronglyUsable) '$place, usable or not told wrongly: $each',
    ]);
    Future<void> visit(String place, void Function() go) async {
      World.shell.close();
      go();
      await World.settle(tester);
      look(place);
    }

    look('the first page');
    expect(
      tester.sentNames,
      containsAll([
        'Stop everything on every machine',
        'Find a command (Ctrl+K)',
        'Add a machine…',
        'Options',
        'About Porelo',
      ]),
    );

    for (final section in Section.values.where((each) => each != Section.block && each != Section.project)) {
      await visit('section ${section.name}', () => World.shell.goTo(section));
    }
    for (final section in MachineSection.values) {
      await visit(
        'machine ${section.name}',
        () => World.shell.choosePlace(ShellPlace(Section.machine, machine: machine, machineSection: section)),
      );
    }
    for (final section in OrganizationSection.values) {
      await visit(
        'organization ${section.name}',
        () => World.shell.choosePlace(
          ShellPlace(Section.organization, organization: view.name, organizationSection: section),
        ),
      );
    }
    await visit('a project', () {
      World.fleet.selectProject('checkout');
      World.shell.openProject(machine, 'checkout');
    });
    final task = World.fleet.tasks.first.name;
    World.fleet.selectTask(task);
    await World.gate.lookAt(World.backend, World.fleet.projects.first.project);
    await World.gate.look(World.backend, World.gate.waiting.first);
    World.logs.open(World.fleet.backend, task, 'agent', machine: World.machines.current.name);
    for (final (place, open) in [
      ('a task', World.shell.openDetail),
      ('the gate', World.shell.openGate),
      ('a review', World.shell.openReview),
      ('what may be reached', World.shell.openEgress),
      ('the backups', World.shell.openBackups),
      ('the operations', World.shell.openOperations),
      ('a log', () => World.shell.openLog(task, 'agent', machine: World.machines.current.name)),
    ]) {
      await visit(place, () {
        World.shell.goTo(Section.work);
        open();
      });
    }

    await visit('the work', () => World.shell.goTo(Section.work));
    await World.tapInView(tester, 'options-menu');
    expect(find.byKey(const Key('zoom-in')), findsOneWidget);
    look('the options menu');
    await World.tapInView(tester, 'options-menu');
    await iOpenTheCommandFinder(tester);
    expect(find.byKey(const Key('command-query')), findsOneWidget);
    look('the command finder');

    expect(wrong, isEmpty);
  });

  // Harm: a page kept gray while its machine is away offers a screen reader each of its buttons and fields.
  testWidgets('what lies under a page that takes no press is sent as not usable, and an edge to drag as usable', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              AbsorbPointer(
                child: Column(
                  children: [
                    FilledButton(onPressed: () {}, child: const Text('Under it')),
                    const TextField(decoration: InputDecoration(labelText: 'Field under it')),
                  ],
                ),
              ),
              FilledButton(onPressed: () {}, child: const Text('Beside it')),
              Semantics(
                slider: true,
                label: 'Edge',
                child: GestureDetector(onHorizontalDragUpdate: (_) {}, child: const SizedBox(width: 9, height: 40)),
              ),
            ],
          ),
        ),
      ),
    );
    expect(tester.sentAsUsable('Under it'), isFalse);
    expect(tester.sentAsUsable('Field under it'), isFalse);
    expect(tester.sentAsUsable('Beside it'), isTrue);
    expect(tester.sentAsUsable('Edge'), isTrue);
  });

  // Harm: a person who hears the window on a Mac meets a gray button without a name, and does not even hear that it is
  // a button. The engine there lets a screen reader ask nothing of a node it is told is not enabled, neither its role
  // and name nor that it is not enabled, so nothing is said of it: the button keeps both, and passes for usable.
  testWidgets('on a Mac a control that cannot be used is sent with its name, never as not enabled', (tester) async {
    final before = desk;
    desk = Desk.of('macos', const {});
    addTearDown(() => desk = before);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              const FilledButton(onPressed: null, child: Text('Off')),
              const IconButton(tooltip: 'Off too', icon: Icon(Icons.tune), onPressed: null),
              const TextField(enabled: false, decoration: InputDecoration(labelText: 'Field off')),
              FilledButton(onPressed: () {}, child: const Text('On')),
            ],
          ),
        ),
      ),
    );
    final sent = {for (final node in (tester.binding as SentSemantics).sentNodes) node.label: node.flags};
    for (final name in ['Off', 'Off too']) {
      expect(sent[name]?.isButton, isTrue, reason: name);
      expect(sent[name]?.isEnabled, Tristate.none, reason: name);
    }
    expect(sent['Field off']?.isEnabled, Tristate.none);
    expect(sent['On']?.isEnabled, Tristate.isTrue);
  });

  // Harm: on Windows, whose engine hands on the tooltip itself, every icon button is read out twice.
  testWidgets('on Windows a tooltip is not sent as the name too', (tester) async {
    final before = desk;
    desk = Desk.of('windows', const {});
    addTearDown(() => desk = before);
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: IconButton(tooltip: 'Options', icon: const Icon(Icons.tune), onPressed: () {}),
        ),
      ),
    );
    expect(tester.namelessButtons.single.tooltip, 'Options');
  });
}
