import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/attention.dart';
import 'package:porelo_frontend/src/app/fleet_model.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/settings.dart';
import 'package:porelo_frontend/src/ui/attention_view.dart';

import '../features/support/world.dart';

/// The dialog a row of *Needs you* opens, while the machine it speaks of comes back.
void main() {
  Future<({Machine machine, FleetModel fleet, FakeBackend backend, Future<void> Function() close})> open(
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final settings = Settings(MemorySettingsStore());
    final backend = FakeBackend(const <Task>[]);
    // Installed here as the row needs it, whether or not the computer running the test has a porelod.
    final machines = Machines(
      settings,
      reach: (_) => backend,
      tunnels: FakeTunnels(),
      poreloIsInstalledHere: () => true,
    );
    final machine = machines.current;
    final fleet = machines.of(machine);
    await fleet.untilAsked();
    final attention = Attention(machines, settings);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AttentionView(
            attention: attention,
            onDecide: (_, _, {required allow}) {},
            onReview: (_) {},
            actionsFor: (_) => [],
          ),
        ),
      ),
    );
    // Closed inside the test: what is resolved keeps a timer until it expires.
    Future<void> close() async {
      await tester.pumpWidget(const SizedBox.shrink());
      attention.dispose();
      machines.dispose();
      settings.dispose();
    }

    fleet.pauseAutomaticRetry();
    backend.absent = const VarlinkDisconnected('Connection refused');
    backend.lose();
    await World.settle(tester);
    await fleet.connect(onItsOwn: true);
    await World.settle(tester);
    await tester.tap(find.text('Not answering').first);
    await World.settle(tester);
    expect(find.byType(AlertDialog), findsOneWidget);
    return (machine: machine, fleet: fleet, backend: backend, close: close);
  }

  Finder inDialog(Finder matching) => find.descendant(of: find.byType(AlertDialog), matching: matching);
  VoidCallback? pressing(WidgetTester tester, String label) =>
      tester.widget<TextButton>(inDialog(find.widgetWithText(TextButton, label))).onPressed;

  // Harm: the machine answers again, and the open dialog goes on saying that it cannot be reached.
  testWidgets('a dialog on a machine that was away says once it is reached again', (tester) async {
    final (:machine, :fleet, :backend, :close) = await open(tester);
    final again = '${machine.name} is reached again.';
    expect(inDialog(find.textContaining('This machine cannot be reached')), findsOneWidget);
    expect(pressing(tester, 'Try again now'), isNotNull);

    // Harm: a try that fails takes the row off the open list for a moment, and the dialog calls the machine back.
    final answer = backend.answersLater = Completer<void>();
    final trying = fleet.connect(onItsOwn: true);
    await tester.pump();
    expect(fleet.reachability, Reachability.connecting);
    expect(find.text(again), findsNothing);
    expect(inDialog(find.textContaining('This machine cannot be reached')), findsOneWidget);
    // Harm: the dialog jumps at each of the window's own tries, its button gray and a line more under it.
    expect(pressing(tester, 'Try again now'), isNotNull);
    expect(inDialog(find.text('the machine is still connecting')), findsNothing);
    answer.complete();
    await trying;
    await World.settle(tester);
    expect(find.text(again), findsNothing);
    expect(inDialog(find.textContaining('This machine cannot be reached')), findsOneWidget);

    backend
      ..answersLater = null
      ..absent = null;
    await fleet.connect(onItsOwn: true);
    await World.settle(tester);
    expect(inDialog(find.text(again)), findsOneWidget);
    expect(inDialog(find.textContaining('cannot be reached')), findsNothing);
    expect(pressing(tester, 'Try again now'), isNull);
    expect(pressing(tester, 'Seen'), isNull);
    await tester.tap(inDialog(find.text('Close')));
    await World.settle(tester);
    expect(find.byType(AlertDialog), findsNothing);
    await close();
  });

  // Harm: Seen resolves the row as well, and the dialog calls a machine reached that is still away.
  testWidgets('a dialog whose row was marked as seen does not say the machine is reached', (tester) async {
    final (:machine, fleet: _, backend: _, :close) = await open(tester);
    await tester.tap(inDialog(find.text('Seen')));
    await World.settle(tester);
    expect(pressing(tester, 'Seen'), isNull);
    expect(find.text('${machine.name} is reached again.'), findsNothing);
    expect(inDialog(find.textContaining('This machine cannot be reached')), findsOneWidget);
    await close();
  });
}
