import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/attention.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/app/task_peers.dart';
import 'package:porelo_frontend/src/ui/attention_view.dart';
import 'package:porelo_frontend/src/ui/peers_view.dart';

import '../features/support/world.dart';
import '../support/expand_list_rows.dart';
import '../support/menu_entries.dart';
import '../support/said.dart';

/// Tasks by the names a person reads, and actions by the tasks they were pressed for.
void main() {
  // Harm: removing one of two tasks called alike takes the other, or the answer names neither.
  testWidgets('of two tasks called alike, the one pressed is removed, and said by its readable name', (tester) async {
    Task called(String name) => Task.from(
      said(contract.Task.fromJson, <String, dynamic>{...wire(World.aTask(name, 'checkout')), 'display': 'Analysis'}),
    );
    const first = 'porelo-checkout_ahead-11111111', second = 'porelo-checkout_ahead-22222222';
    await World.startBackend(<Task>[called(first), called(second)]);
    await World.startApp(tester);
    World.shell.goTo(Section.work);
    await World.settle(tester);
    expect(find.text('Analysis'), findsNWidgets(2));

    await tester.tap(find.byKey(const ValueKey<String>('tile-menu $second')));
    await World.settle(tester);
    final remove = await revealMenuEntryLabeled(tester, 'Remove it');
    await tester.ensureVisible(remove);
    await tester.pump();
    await tester.tap(remove);
    await World.settle(tester);
    expect(find.text('Remove Analysis?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Remove it'));
    await World.settle(tester);

    expect(World.backend.removals.map((each) => each.task).toSet(), {second});
    expect(World.backend.tasksNow.map((each) => each.name), [first]);
    expect(World.fleet.status, startsWith('Analysis was removed.'));
  });

  // Harm: work started later in a container of the same name puts its name on how the earlier one came out.
  testWidgets('a row kept for how it came out keeps the name of its own task', (tester) async {
    const name = 'porelo-checkout_ahead-11111111';
    Task called(String display, {required bool failed}) => Task.from(
      said(contract.Task.fromJson, <String, dynamic>{
        ...wire(World.aTask(name, 'checkout')),
        'display': display,
        if (failed) ...{'running': false, 'activity': 'DEAD', 'state': 'Exited (1) 2 minutes ago', 'waiting': 1},
      }),
    );
    await World.startBackend(<Task>[called('First analysis', failed: true)]);
    await World.startApp(tester);
    World.shell.goTo(Section.attention);
    await World.settle(tester);
    expect(find.textContaining('First analysis'), findsWidgets);
    World.backend.sayStarts(null, tasks: [called('Second analysis', failed: false)]);
    await World.settle(tester);
    await expandListRows(tester);
    final kept = find.byKey(const Key('recently-resolved'));
    expect(find.descendant(of: kept, matching: find.textContaining('First analysis')), findsWidgets);
    expect(find.descendant(of: kept, matching: find.textContaining('Second analysis')), findsNothing);
  });

  // Harm: whoever holds messages to another task of the project cannot tell which one it is.
  testWidgets('another task among the peers is called as in the lists, a peer outside by its own name', (tester) async {
    TalkPeer peer(String name, String address, String trust) =>
        TalkPeer(name: name, address: address, trust: trust, perDay: 10, mode: 'prompt', held: false);
    final task = World.aTask('porelo-checkout-login', 'checkout');
    final backend = FakeBackend([task])
      ..peersOf[task.name] = [peer('ahead-11111111', 'matrix:', 'vouched'), peer('alice', 'mail:a@b', 'external')];
    addTearDown(backend.stop);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PeersDialog(peers: TaskPeers(backend, task)..load(), called: (task, {project}) => 'The analysis'),
        ),
      ),
    );
    await World.settle(tester);
    expect(find.text('The analysis'), findsOneWidget);
    expect(find.text('alice'), findsOneWidget);
    expect(find.text('ahead-11111111'), findsNothing);
  });

  // Harm: a caption that holds a machine's name hides which machine asks.
  test('a caption that holds the name of the machine does not stand for it', () {
    expect(NeedsYouTitle.of(AttentionKind.ranOut, 'fix build-box asked', 'build-box'), endsWith(' · build-box'));
  });
}
