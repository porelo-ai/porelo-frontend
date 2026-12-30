import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/ui/machine_projects_list.dart';
import 'package:porelo_frontend/src/ui/command_menu.dart';

import '../features/support/world.dart';
import '../features/support/tiles.dart';

void main() {
  // Harm: an unreported default project must still allow deliberate removal of its repositories.
  testWidgets('the default item page and finder retain repository management before the daemon lists default', (
    tester,
  ) async {
    await World.startBackend(World.work);
    World.backend.theProjectsItHas.removeWhere((project) => project.name == defaultProject);
    World.backend.inDefault = [
      const DefaultRepository(name: 'api', upstream: 'https://forge.example.org/acme/api.git', checkout: ''),
    ];
    await World.startApp(tester);
    final machine = World.machines.current;
    await toTheMachinesProjects(tester);
    await World.tapInView(tester, 'project ${machine.name}/default');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await World.settle(tester);
    await tester.enterText(find.byKey(const Key('command-query')), 'Repositories of the Default project');
    await World.settle(tester);
    final command = find.widgetWithText(ListTile, 'Repositories of the Default project');
    expect(tester.widget<ListTile>(command).enabled, isTrue);
    await tester.tap(command);
    await World.settle(tester);
    await World.tapInView(tester, 'default-remove api');
    expect(World.backend.inDefault, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  // Harm: a machine page must never stop a different machine after current selection changes.
  testWidgets('a machine page stops only its own machine while a different machine is current', (tester) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    final first = World.machines.current;
    const second = Machine(name: 'elsewhere', socketPath: '/unused');
    await World.machines.add(second);
    World.shell.openMachine(first);
    await World.settle(tester);
    World.machines.select(second);
    await World.settle(tester);
    final panic = tester.widget<OutlinedButton>(find.byKey(const Key('machine.panic')));
    expect(panic.onPressed, isNotNull);
    await World.tapInView(tester, 'machine.panic');
    await World.tapInView(tester, 'stop-it-all');
    expect(World.backend.panics, [true, false]);
    expect(World.elsewhere.panics, isEmpty);
    expect(World.shell.place.machine, first);
    expect(World.machines.current, second);
  });

  // Harm: a default row on another machine can start work on the current machine instead.
  for (final size in [const Size(1280, 800), const Size(390, 844)]) {
    testWidgets('a default row keeps its machine at ${size.width}', (tester) async {
      await World.startBackend(World.work);
      await World.startApp(tester);
      const second = Machine(name: 'offline', socketPath: '/unused');
      await World.machines.add(second);
      World.elsewhere.absent = const Disconnected('not connected');
      await World.machines.of(second).refresh(quietly: true);
      tester.view.physicalSize = size;
      final opened = <({Machine machine, String project})>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(
              children: [
                for (final row in machineProjectRows(
                  machine: second,
                  machines: World.machines,
                  organization: null,
                  onProject: (project) => opened.add((machine: second, project: project)),
                  projectCommands: (_) => const [],
                ))
                  row.row,
              ],
            ),
          ),
        ),
      );
      await World.settle(tester);
      expect(find.text('Default'), findsOneWidget);
      await World.tapInView(tester, 'project offline/default');
      expect(opened, [(machine: second, project: defaultProject)]);
      final row = find.byKey(const Key('projects-menu offline/default'));
      final menu = tester.widget<CommandMenu>(row);
      expect(menu.commands.map((command) => command.label), ['Open']);
      expect(tester.takeException(), isNull);
    });
  }
}
