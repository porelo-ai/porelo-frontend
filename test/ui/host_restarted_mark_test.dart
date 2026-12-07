import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/machines.dart';

import '../features/support/tiles.dart';
import '../features/support/world.dart';

HostHolds _restart() => HostHolds(
  holds: const [StartsHold(kind: 'restart', id: 'r-1', since: '2026-12-07T10:00:00Z')],
  restartedAt: DateTime.utc(2026, 12, 7, 10),
);

Finder _mark(String machine) => find.descendant(of: railEntryFor(machine), matching: find.byTooltip('Restarted'));

void main() {
  // Harm: a held host looks like any other in the tree, so nobody who is not on its page learns it waits.
  testWidgets('a held host has the mark at its own row while the hold stands, and a lifted one loses it', (
    tester,
  ) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    await World.machines.add(const Machine(name: 'elsewhere', socketPath: '/unused'));
    await World.settle(tester);
    await toTheMachines(tester);
    final here = World.machines.current.name;
    expect(_mark(here), findsNothing);
    World.backend.sayHolds(_restart());
    await World.fleet.refresh();
    await World.settle(tester);
    expect(_mark(here), findsOneWidget);
    expect(_mark('elsewhere'), findsNothing);
    World.backend.sayHolds(const HostHolds(holds: []));
    await World.fleet.refresh();
    await World.settle(tester);
    expect(_mark(here), findsNothing);
  });

  // Harm: a host that stopped answering keeps saying it was restarted, or a host that says nothing of holds does.
  testWidgets('a host that says no hold has no mark, and one that does not answer shows none', (tester) async {
    await World.startBackend(World.work);
    World.backend.sayHolds(_restart());
    await World.startApp(tester);
    await toTheMachines(tester);
    final here = World.machines.current.name;
    expect(_mark(here), findsOneWidget);
    World.fleet.pauseAutomaticRetry();
    World.backend.absent = const VarlinkDisconnected('gone');
    await World.fleet.connect();
    await World.settle(tester);
    expect(_mark(here), findsNothing);
    expect(find.byTooltip('Not answering'), findsWidgets);
  });

  // Harm: the planning row is marked as restarted, as if planning stood on the host's hold.
  testWidgets('Planning has no mark: the host\'s own row alone carries it', (tester) async {
    await World.startBackend(World.work);
    World.backend.sayHolds(_restart());
    await World.startApp(tester);
    await toTheMachines(tester);
    expect(find.text('Planning'), findsWidgets);
    expect(find.byTooltip('Restarted'), findsOneWidget);
  });
}
