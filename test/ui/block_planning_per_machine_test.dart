import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_block/porelo_block.dart';
import 'package:porelo_block/testing.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';

import '../features/support/world.dart';

/// Planning with its Board and Open work, as a block answers them for one machine.
List<BlockEntry> _planning() => const [
  BlockEntry(id: 'planning', place: 'planning', label: 'Planning', icon: Icons.event_note, startsOpen: true),
  BlockEntry(id: 'board', parent: 'planning', place: 'board', label: 'Board', icon: Icons.view_kanban),
  BlockEntry(id: 'work', parent: 'planning', place: 'work', label: 'Open work', icon: Icons.work_outline),
];

void main() {
  late FakeBlock block;
  late BlockHost host;

  /// A window whose block, standing in for the planner's (under an id of its own, beside the stand-in the feature steps
  /// use), answers Planning for each of two machines and nothing for
  /// none.
  Future<void> start(WidgetTester tester, {bool alsoAtTheTop = false}) async {
    await World.startBackend(World.work);
    World.makeBlocks = (hostOf) {
      host = hostOf('machine-planning');
      block = FakeBlock(id: 'machine-planning', name: 'Planning')
        ..pages = (place, frame) => Text('page ${place.machine}/${place.place}');
      return [block];
    };
    await World.startApp(tester);
    World.elsewhere.publish(World.work);
    tester.view
      ..physicalSize = const Size(1280, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await World.machines.add(const Machine(name: 'elsewhere', socketPath: '/tmp/world-elsewhere.sock'));
    for (final machine in World.machines.all) {
      block.entries(machine.name).value = _planning();
    }
    if (alsoAtTheTop) block.entries(null).value = _planning();
    await World.settle(tester);
    World.shell.toggleFold(ShellPlace.machineKey('elsewhere'));
    await World.settle(tester);
  }

  Finder row(String? machine, String place) =>
      find.byKey(ValueKey('rail ${ShellPlace.blockKey('machine-planning', machine, place)}'));

  // Harm: a person with several machines finds one Planning at the top that cannot say whose board it shows, or finds
  // none under a machine they watch.
  testWidgets('Planning stands under each watched machine with Board and Open work, and none stands at the top', (
    tester,
  ) async {
    await start(tester);
    final names = [for (final machine in World.machines.all) machine.name];
    expect(names, hasLength(2));
    for (final name in names) {
      expect(row(name, 'planning'), findsOneWidget, reason: 'Planning under $name');
      expect(row(name, 'board'), findsOneWidget, reason: 'Board under $name');
      expect(row(name, 'work'), findsOneWidget, reason: 'Open work under $name');
    }
    expect(row(null, 'planning'), findsNothing);
    expect(row(null, 'board'), findsNothing);
  });

  // Harm: a block that still answers for none leaves a Planning row at the top, as the old window drew it.
  testWidgets('a block that still answers Planning for none is drawn at the top, so the answer is what moves it', (
    tester,
  ) async {
    await start(tester, alsoAtTheTop: true);
    expect(row(null, 'planning'), findsOneWidget);
  });

  // Harm: after a restart, the person's open planning of one machine is shown as another machine's, or as none.
  testWidgets('a place on a machine opens that machine\'s planning after a restart', (tester) async {
    await start(tester);
    host.go(const BlockPlace(machine: 'elsewhere', place: 'board'));
    await World.settle(tester);
    expect(find.text('page elsewhere/board'), findsOneWidget);
    await World.restartApp(tester);
    await World.settle(tester);
    expect(World.shell.place.block, 'machine-planning');
    expect(World.shell.place.blockPlace, const BlockPlace(machine: 'elsewhere', place: 'board'));
    expect(find.text('page elsewhere/board'), findsOneWidget);
    expect(find.text('page ${World.machines.current.name}/board'), findsNothing);
  });

  // Harm: a place of a window before this one, which named no machine, is dropped and the person lands on the start
  // page instead of their planning.
  testWidgets('a saved place that names no machine is kept as it was, for the block to open', (tester) async {
    await start(tester);
    host.go(const BlockPlace(place: 'board'));
    await World.settle(tester);
    await World.restartApp(tester);
    await World.settle(tester);
    expect(World.shell.place.blockPlace, const BlockPlace(place: 'board'));
    expect(find.text('page null/board'), findsOneWidget);
  });
}
