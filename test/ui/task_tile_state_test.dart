import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/src/app/attention.dart';
import 'package:porelo_frontend/src/ui/attention_view.dart';

import '../features/support/world.dart';

void main() {
  // Harm: work waiting on a person reads as having only no terminal, which a machine also says of
  // a terminal never opened.
  testWidgets('a row waiting on a person says that, with no terminal open', (tester) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    final machine = World.machines.current;
    String said(Demand demand) => WorkRow.sentenceOf(
      Tile(machine: machine, fleet: World.machines.of(machine), demand: demand),
      terminalEnded: true,
    );
    expect(said(Demand.quiet), 'No terminal is open in it');
    expect(said(Demand.working), 'No terminal is open in it');
    expect(said(Demand.gate), 'Its work waits for review');
    expect(said(Demand.held), 'Waits for you');
    expect(said(Demand.ended), 'Its agent ended');
    expect(said(Demand.question), startsWith('Waiting on'));
    final ids = {
      for (final demand in [Demand.gate, Demand.held, Demand.ended])
        Attention.causeId(Tile(machine: machine, fleet: World.machines.of(machine), demand: demand)),
    };
    expect(ids, hasLength(3), reason: 'all of them can stand under Needs you at once');
  });

  // Harm: an opened row says twice that no terminal is open, so it reads as two things gone.
  testWidgets('an opened row with no terminal says so once, and beside a person it waits on', (tester) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    final machine = World.machines.current;
    Future<int> said(Demand demand) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WorkRow(
              tile: Tile(machine: machine, fleet: World.machines.of(machine), demand: demand),
              actions: const [],
              terminalEnded: true,
            ),
          ),
        ),
      );
      return find.textContaining('No terminal is open in it').evaluate().length;
    }

    expect(await said(Demand.quiet), 1);
    expect(await said(Demand.working), 1);
    expect(await said(Demand.gate), 1);
    expect(find.text('Its work waits for review'), findsOneWidget);
    expect(await said(Demand.ended), 1);
    expect(find.text('Its agent ended'), findsOneWidget);
    expect(await said(Demand.done), 1);
  });
}
