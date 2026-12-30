import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';

import '../features/support/tiles.dart';
import '../features/support/world.dart';

String get _earlier => DateTime.now().subtract(const Duration(minutes: 5)).toUtc().toIso8601String();

StartsHold _emergency(String id, {String by = 'person:cli'}) =>
    StartsHold(kind: 'emergency', id: id, since: _earlier, by: by);

StartsHold _host(String id) =>
    StartsHold(kind: 'host', id: id, since: _earlier, by: 'host:porelo-host', reasons: const ['lock']);

StartsHold _restart(String id) => StartsHold(kind: 'restart', id: id, since: _earlier);

Future<void> _page(WidgetTester tester) => toTheMachinesPage(tester, World.machines.current.name);

Finder get _stopHold => find.byKey(const Key('host-emergency-hold'));
Finder get _hostHold => find.byKey(const Key('host-set-hold'));

/// The emergency stop's hold, and the host's, on the machine's page, in *Needs you* and at the machine's row.
void main() {
  // Harm: after an emergency stop set from the command line, the window shows nothing, and the person believes work
  // that starts by itself still runs, or never learns how to lift it.
  testWidgets('a stop\'s hold shows on the page with since and by, and offers Lift the stop', (tester) async {
    await World.startBackend(World.work);
    World.backend.sayHolds(HostHolds(holds: [_emergency('e-1')]));
    await World.startApp(tester);
    await _page(tester);
    expect(_stopHold, findsOneWidget);
    final says = tester.widget<Text>(find.byKey(const Key('host-emergency-says'))).data!;
    expect(says, contains('was stopped at '));
    expect(says, contains('you on the command line'));
    expect(find.textContaining('does not start until you lift the stop'), findsOneWidget);
    expect(find.byKey(const Key('host-let-run-on')), findsOneWidget);
    expect(find.byKey(const Key('host-go-on')), findsNothing);
  });

  // Harm: a hold only the host lifts is offered to the person, who presses it and is refused, or believes it lifted.
  testWidgets('a host\'s hold shows its kind and reason and offers no lift', (tester) async {
    await World.startBackend(World.work);
    World.backend.sayHolds(HostHolds(holds: [_host('h-1')]));
    await World.startApp(tester);
    await _page(tester);
    expect(_hostHold, findsOneWidget);
    final says = tester.widget<Text>(find.byKey(const Key('host-set-hold-says'))).data!;
    expect(says, contains('your account there is locked'));
    expect(says, contains('Only the host lifts it'));
    expect(find.byKey(const Key('host-let-run-on')), findsNothing);
    expect(find.byKey(const Key('host-go-on')), findsNothing);
  });

  // Harm: one hold hides another, so lifting the one the person sees leaves work held without a word, or a lift ends
  // the other kind as well.
  testWidgets('a stop\'s, the host\'s and a restart\'s holds all show, the stop\'s above the restart\'s', (
    tester,
  ) async {
    await World.startBackend(World.work);
    World.backend.sayHolds(HostHolds(holds: [_restart('r-1'), _host('h-1'), _emergency('e-1')]));
    await World.startApp(tester);
    await _page(tester);
    expect(_stopHold, findsOneWidget);
    expect(_hostHold, findsOneWidget);
    expect(find.byKey(const Key('host-restarted-says')), findsOneWidget);
    expect(
      tester.getTopLeft(_stopHold).dy,
      lessThan(tester.getTopLeft(find.byKey(const Key('host-restarted-says'))).dy),
    );
  });

  // Harm: lifting the stop's hold lifts another id or kind, or another machine's.
  testWidgets('Lift the stop asks once and lifts the stop\'s hold that was read, leaving the restart\'s', (
    tester,
  ) async {
    await World.startBackend(World.work);
    World.backend.sayHolds(HostHolds(holds: [_restart('r-1'), _emergency('e-1')]));
    World.backend.whenLifted = (id) =>
        World.backend.sayHolds(HostHolds(holds: [...World.backend.holdsNow!.holds!.where((each) => each.id != id)]));
    await World.startApp(tester);
    await _page(tester);
    await tester.tap(find.byKey(const Key('host-let-run-on')));
    await World.settle(tester);
    final host = World.machines.current.name;
    expect(find.text('Lift the stop on $host?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('host-go-on-confirm')));
    await World.settle(tester);
    expect(World.backend.lifts, [('emergency', 'e-1')]);
    expect(_stopHold, findsNothing);
    expect(find.byKey(const Key('host-restarted-says')), findsOneWidget);
  });

  // Harm: a lift of a stop's hold that no longer stands is told as a failure, and the person presses again and again.
  testWidgets('a stop\'s hold no longer standing counts as lifted', (tester) async {
    await World.startBackend(World.work);
    World.backend.sayHolds(HostHolds(holds: [_emergency('e-1')]));
    World.backend.liftFails = const LiftRefused('NotHeld', 'emergency', 'e-1');
    await World.startApp(tester);
    await _page(tester);
    await tester.tap(find.byKey(const Key('host-let-run-on')));
    await World.settle(tester);
    // Not pushed: only the read again after the refusal can tell the window.
    World.backend.holdsNow = const HostHolds(holds: []);
    await tester.tap(find.byKey(const Key('host-go-on-confirm')));
    await World.settle(tester);
    expect(find.byKey(const Key('host-go-on-refused')), findsNothing);
    expect(find.byType(AlertDialog), findsNothing);
    expect(_stopHold, findsNothing);
  });

  // Harm: a lift refused as not held, read again without an answer about the holds, is told as lifted.
  testWidgets('a stop\'s hold not held, read again with no answer about holds, is never said lifted', (tester) async {
    await World.startBackend(World.work);
    World.backend.sayHolds(HostHolds(holds: [_emergency('e-1')]));
    World.backend.liftFails = const LiftRefused('NotHeld', 'emergency', 'e-1');
    await World.startApp(tester);
    await _page(tester);
    await tester.tap(find.byKey(const Key('host-let-run-on')));
    await World.settle(tester);
    World.backend.holdsNow = const HostHolds();
    await tester.tap(find.byKey(const Key('host-go-on-confirm')));
    await World.settle(tester);
    expect(find.byKey(const Key('host-go-on-refused')), findsOneWidget);
    expect(find.byType(AlertDialog), findsOneWidget);
  });

  // Harm: Go on after a restart promises that work starts by itself again, while the stop's hold still holds it.
  testWidgets('a restart\'s Go on with a stop\'s hold standing says that hold stays', (tester) async {
    await World.startBackend(World.work);
    World.backend.sayHolds(HostHolds(holds: [_restart('r-1'), _emergency('e-1')]));
    await World.startApp(tester);
    await _page(tester);
    await World.tapInView(tester, 'host-go-on');
    await World.settle(tester);
    final stays = tester.widget<Text>(find.byKey(const Key('host-go-on-others'))).data!;
    expect(stays, contains('emergency stop'));
    expect(stays, contains('still holds'));
  });

  // Harm: a machine that never answered the field is shown as free, or as held.
  testWidgets('a machine that does not answer the field shows no word of a hold', (tester) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    await _page(tester);
    expect(_stopHold, findsNothing);
    expect(_hostHold, findsNothing);
    expect(find.textContaining('holds back'), findsNothing);
    expect(find.textContaining('run on'), findsNothing);
  });

  // Harm: Needs you says a stopped machine was restarted, and the person looks for a restart that never was.
  testWidgets('Needs you names the stop\'s hold, not a restart, and the machine\'s row is marked held', (tester) async {
    await World.startBackend(World.work);
    World.backend.sayHolds(HostHolds(holds: [_emergency('e-1')]));
    await World.startApp(tester);
    World.shell.goTo(Section.attention);
    await World.settle(tester);
    expect(find.textContaining('Emergency stop · '), findsWidgets);
    expect(find.textContaining('Restarted'), findsNothing);
    expect(find.byTooltip('Held'), findsOneWidget);
  });

  // Harm: on another machine's page the finder lifts the current machine's hold, and the person believes the machine
  // they look at runs on.
  testWidgets('the finder\'s Lift the stop lifts the hold of the machine whose page is open', (tester) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    final first = World.machines.current;
    const second = Machine(name: 'elsewhere', socketPath: '/unused');
    await World.machines.add(second);
    await World.settle(tester);
    World.backend.sayHolds(HostHolds(holds: [_emergency('e-here')]));
    World.elsewhere.sayHolds(HostHolds(holds: [_emergency('e-there')]));
    World.elsewhere.whenLifted = (id) => World.elsewhere.sayHolds(const HostHolds(holds: []));
    World.shell.openMachine(second);
    await World.settle(tester);
    expect(World.machines.current, first);
    final entry = await _inTheFinder(tester);
    expect(tester.widget<ListTile>(entry).enabled, isTrue);
    await tester.tap(entry);
    await World.settle(tester);
    // The finder shows where it lives: the open machine's page, never the current machine's.
    expect(World.shell.place.machine, second);
    await tester.tap(find.byKey(const Key('host-let-run-on')));
    await World.settle(tester);
    expect(find.text('Lift the stop on elsewhere?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('host-go-on-confirm')));
    await World.settle(tester);
    expect(World.elsewhere.lifts, [('emergency', 'e-there')]);
    expect(World.backend.lifts, isEmpty);
    expect(World.machines.current, first);
  });

  // Harm: away from the machine's page nothing shows how a stop is lifted, or the button stays once none stands.
  testWidgets('the title bar lifts one or all stops from any page, and offers nothing once none stands', (
    tester,
  ) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    final bar = find.byKey(const Key('lift-stop-bar'));
    expect(bar, findsNothing);
    await World.machines.add(const Machine(name: 'elsewhere', socketPath: '/unused'));
    World.backend.sayHolds(HostHolds(holds: [_emergency('e-here')]));
    World.elsewhere.sayHolds(HostHolds(holds: [_emergency('e-there')]));
    World.backend.whenLifted = (id) => World.backend.sayHolds(const HostHolds(holds: []));
    World.elsewhere.whenLifted = (id) => World.elsewhere.sayHolds(const HostHolds(holds: []));
    World.shell.goTo(Section.work);
    await World.settle(tester);
    await tester.tap(bar);
    await World.settle(tester);
    await tester.tap(find.byKey(const ValueKey<String>('lift-stop elsewhere')));
    await World.settle(tester);
    expect(World.elsewhere.lifts, [('emergency', 'e-there')]);
    expect(World.backend.lifts, isEmpty);
    await tester.tap(find.text('Close'));
    await World.settle(tester);
    await tester.tap(bar);
    await World.settle(tester);
    await tester.tap(find.byKey(const Key('host-go-on-confirm')));
    await World.settle(tester);
    expect(World.backend.lifts, [('emergency', 'e-here')]);
    expect(bar, findsNothing);
  });

  // Harm: the finder offers to lift a hold on a machine no stop holds, because the current machine is held.
  testWidgets('the finder\'s Lift the stop follows the open page\'s machine when only the current one is held', (
    tester,
  ) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    const second = Machine(name: 'elsewhere', socketPath: '/unused');
    await World.machines.add(second);
    await World.settle(tester);
    World.backend.sayHolds(HostHolds(holds: [_emergency('e-here')]));
    World.elsewhere.sayHolds(const HostHolds(holds: []));
    World.shell.openMachine(second);
    await World.settle(tester);
    final entry = await _inTheFinder(tester);
    expect(tester.widget<ListTile>(entry).enabled, isFalse);
    expect(
      find.descendant(of: entry, matching: find.textContaining('no emergency stop holds this machine')),
      findsOneWidget,
    );
  });

  _awayFromMachinePages();
}

// Harm: away from any machine's page the finder's Lift the stop leads nowhere, or to a machine other than the current.
void _awayFromMachinePages() => testWidgets(
  'away from a machine\'s page the finder\'s Lift the stop leads to the current machine\'s hold',
  (tester) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    const second = Machine(name: 'elsewhere', socketPath: '/unused');
    await World.machines.add(second);
    await World.settle(tester);
    final current = World.machines.current;
    World.backend.sayHolds(HostHolds(holds: [_emergency('e-here')]));
    World.elsewhere.sayHolds(HostHolds(holds: [_emergency('e-there')]));
    World.shell.goTo(Section.attention);
    await World.settle(tester);
    final entry = await _inTheFinder(tester);
    expect(tester.widget<ListTile>(entry).enabled, isTrue);
    await tester.tap(entry);
    await World.settle(tester);
    expect(World.shell.place.machine, current);
    await tester.tap(find.byKey(const Key('host-let-run-on')));
    await World.settle(tester);
    await tester.tap(find.byKey(const Key('host-go-on-confirm')));
    await World.settle(tester);
    expect(World.backend.lifts, [('emergency', 'e-here')]);
    expect(World.elsewhere.lifts, isEmpty);
  },
);

/// Opens the finder and types for its Lift the stop entry, which it returns.
Future<Finder> _inTheFinder(WidgetTester tester) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await World.settle(tester);
  const label = 'Lift the stop on this machine';
  await tester.enterText(find.byKey(const Key('command-query')), label);
  await World.settle(tester);
  return find.widgetWithText(ListTile, label);
}
