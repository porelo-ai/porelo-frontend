import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/host_hold_words.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';

import '../features/support/tiles.dart';
import '../features/support/world.dart';

DateTime get _earlier => DateTime.now().subtract(const Duration(minutes: 5));

HostHolds _restart(String id, {DateTime? at}) => HostHolds(
  holds: [StartsHold(kind: 'restart', id: id, since: (at ?? _earlier).toUtc().toIso8601String())],
  restartedAt: at ?? _earlier,
);

Future<void> _page(WidgetTester tester, [String? machine]) =>
    toTheMachinesPage(tester, machine ?? World.machines.current.name);

Future<void> _needs(WidgetTester tester) async {
  World.shell.goTo(Section.attention);
  await World.settle(tester);
}

Finder get _message => find.byKey(const Key('host-restarted'));

void main() {
  // Harm: a restarted host's held work waits and the person is told nowhere, so it waits for ever.
  testWidgets('a held host shows its message on its page and in Needs you, the same words in both', (tester) async {
    await World.startBackend(World.work);
    World.backend.sayHolds(_restart('r-1'));
    await World.startApp(tester);
    final host = World.machines.current.name;
    await _page(tester);
    final onPage = tester.widget<Text>(find.byKey(const Key('host-restarted-says'))).data;
    expect(onPage, startsWith('$host was restarted at '));
    expect(find.text(heldWorkWords), findsOneWidget);
    await _needs(tester);
    expect(find.byKey(const Key('host-restarted-says')), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('host-restarted-says'))).data, onPage);
    expect(find.text(heldWorkWords), findsOneWidget);
  });

  // Harm: a host that never said it holds anything, or said none, is shown as restarted.
  testWidgets('a host that says no hold, or none, shows no word of a restart', (tester) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    await _page(tester);
    expect(_message, findsNothing);
    World.backend.sayHolds(const HostHolds(holds: []));
    await World.fleet.refresh();
    await World.settle(tester);
    expect(_message, findsNothing);
    expect(find.textContaining('restarted'), findsNothing);
    await _needs(tester);
    expect(_message, findsNothing);
  });

  // Harm: one confirmation is skipped, or a Go on that was not confirmed lets work start by itself.
  testWidgets('Go on asks once, names the host and what it releases, and Not yet leaves it held', (tester) async {
    await World.startBackend(World.work);
    World.backend.sayHolds(_restart('r-1'));
    await World.startApp(tester);
    await _page(tester);
    await tester.tap(find.byKey(const Key('host-go-on')));
    await World.settle(tester);
    final host = World.machines.current.name;
    expect(find.text('Let $host go on?'), findsOneWidget);
    expect(find.text(goOnReleases), findsOneWidget);
    expect(find.text(goOnTouchesNoOther), findsOneWidget);
    await tester.tap(find.text('Not yet'));
    await World.settle(tester);
    expect(World.backend.lifts, isEmpty);
    expect(_message, findsOneWidget);
  });

  // Harm: Go on at one place leaves the message at the other, or lifts without the id the person saw.
  testWidgets('Go on on the page lifts the hold that was read, once, and the page and Needs you lose the message', (
    tester,
  ) async {
    await World.startBackend(World.work);
    World.backend.sayHolds(_restart('r-1'));
    World.backend.whenLifted = (_) => World.backend.sayHolds(const HostHolds(holds: []));
    await World.startApp(tester);
    await _page(tester);
    await tester.tap(find.byKey(const Key('host-go-on')));
    await World.settle(tester);
    await tester.tap(find.byKey(const Key('host-go-on-confirm')));
    await World.settle(tester);
    expect(World.backend.lifts, [('restart', 'r-1')]);
    expect(_message, findsNothing);
    await _needs(tester);
    expect(_message, findsNothing);
  });

  // Harm: the person lets the host go on from Needs you and the page still says it is held.
  testWidgets('Go on in Needs you lifts the same hold', (tester) async {
    await World.startBackend(World.work);
    World.backend.sayHolds(_restart('r-1'));
    World.backend.whenLifted = (_) => World.backend.sayHolds(const HostHolds(holds: []));
    await World.startApp(tester);
    await _needs(tester);
    await tester.tap(find.byKey(const Key('host-go-on')));
    await World.settle(tester);
    await tester.tap(find.byKey(const Key('host-go-on-confirm')));
    await World.settle(tester);
    expect(World.backend.lifts, [('restart', 'r-1')]);
    await _page(tester);
    expect(_message, findsNothing);
  });

  // Harm: a second restart that came meanwhile is taken as released, and work starts that the person never let go.
  testWidgets('a lift of a hold that no longer stands reads the host again and shows the newer restart as its own', (
    tester,
  ) async {
    await World.startBackend(World.work);
    World.backend.sayHolds(_restart('r-1'));
    await World.startApp(tester);
    await _page(tester);
    World.backend.liftFails = const LiftRefused('NotHeld', 'restart', 'r-1');
    World.backend.holdsNow = _restart('r-2');
    await tester.tap(find.byKey(const Key('host-go-on')));
    await World.settle(tester);
    await tester.tap(find.byKey(const Key('host-go-on-confirm')));
    await World.settle(tester);
    expect(World.backend.lifts, [('restart', 'r-1')]);
    expect(_message, findsOneWidget);
    await tester.tap(find.byKey(const Key('host-go-on')));
    await World.settle(tester);
    await tester.tap(find.byKey(const Key('host-go-on-confirm')));
    await World.settle(tester);
    expect(World.backend.lifts.last, ('restart', 'r-2'));
  });

  // Harm: a hold that was already lifted elsewhere is reported as an error to a person who did what was asked.
  testWidgets('a lift of a hold that no longer stands, with no newer one, counts as lifted', (tester) async {
    await World.startBackend(World.work);
    World.backend.sayHolds(_restart('r-1'));
    await World.startApp(tester);
    await _page(tester);
    World.backend.liftFails = const LiftRefused('NotHeld', 'restart', 'r-1');
    World.backend.holdsNow = const HostHolds(holds: []);
    await tester.tap(find.byKey(const Key('host-go-on')));
    await World.settle(tester);
    await tester.tap(find.byKey(const Key('host-go-on-confirm')));
    await World.settle(tester);
    expect(_message, findsNothing);
    expect(find.byKey(const Key('host-go-on-refused')), findsNothing);
  });

  // Harm: a refusal is swallowed and the person believes the host went on.
  testWidgets('another refusal is said in the dialog and the hold stays shown', (tester) async {
    await World.startBackend(World.work);
    World.backend.sayHolds(_restart('r-1'));
    await World.startApp(tester);
    await _page(tester);
    World.backend.liftFails = const LiftRefused('NotAllowed', 'restart', 'r-1');
    await tester.tap(find.byKey(const Key('host-go-on')));
    await World.settle(tester);
    await tester.tap(find.byKey(const Key('host-go-on-confirm')));
    await World.settle(tester);
    expect(find.byKey(const Key('host-go-on-refused')), findsOneWidget);
    expect(_message, findsOneWidget);
  });

  // Harm: a host that lost contact is shown as restarted or as released, from what it last said.
  testWidgets('a host that does not answer shows no message and no Go on, and says it is not known', (tester) async {
    await World.startBackend(World.work);
    World.backend.sayHolds(_restart('r-1'));
    await World.startApp(tester);
    World.fleet.pauseAutomaticRetry();
    World.backend.absent = const VarlinkDisconnected('gone');
    await World.fleet.connect();
    await World.settle(tester);
    await _page(tester);
    expect(_message, findsNothing);
    expect(find.byKey(const Key('host-go-on')), findsNothing);
    expect(find.byKey(const Key('host-restart-not-known')), findsOneWidget);
    await _needs(tester);
    expect(_message, findsNothing);
    expect(find.byKey(const Key('host-go-on')), findsNothing);
    expect(find.byKey(ValueKey('attention-row host restarted ${World.machines.current.name}')), findsNothing);
  });

  // Harm: Go on at one host releases the other.
  testWidgets('two held hosts: Go on at one leaves the other held', (tester) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    await World.machines.add(const Machine(name: 'elsewhere', socketPath: '/unused'));
    await World.settle(tester);
    World.backend.sayHolds(_restart('r-1'));
    World.elsewhere.sayHolds(_restart('e-1'));
    World.backend.whenLifted = (_) => World.backend.sayHolds(const HostHolds(holds: []));
    await _needs(tester);
    expect(find.byKey(const Key('host-restarted-says')), findsNWidgets(2));
    await tester.tap(find.byKey(const Key('host-go-on')).first);
    await World.settle(tester);
    await tester.tap(find.byKey(const Key('host-go-on-confirm')));
    await World.settle(tester);
    expect(find.byKey(const Key('host-restarted-says')), findsOneWidget);
    expect(World.elsewhere.lifts, isEmpty);
    expect(World.backend.lifts, hasLength(1));
  });

  // Harm: a hold of a kind this build does not know reads as none, and the host looks free.
  testWidgets('a hold of an unknown kind is shown by its word, and Go on lifts only that hold', (tester) async {
    await World.startBackend(World.work);
    World.backend.sayHolds(
      const HostHolds(
        holds: [StartsHold(kind: 'maintenance', id: 'm-1', since: '2026-12-07T10:00:00Z')],
      ),
    );
    await World.startApp(tester);
    await _page(tester);
    expect(find.textContaining('maintenance'), findsWidgets);
    await tester.tap(find.byKey(const Key('host-go-on')));
    await World.settle(tester);
    await tester.tap(find.byKey(const Key('host-go-on-confirm')));
    await World.settle(tester);
    expect(World.backend.lifts, [('maintenance', 'm-1')]);
  });

  // Harm: the time of a restart days ago reads as if it were today's.
  test('the time names its date where it is not today, and a restart without a time names none', () {
    final now = DateTime(2026, 12, 7, 15, 30);
    expect(restartedWords('box', DateTime(2026, 12, 7, 9, 5), now: now), 'box was restarted at 09:05.');
    expect(restartedWords('box', DateTime(2026, 12, 4, 9, 5), now: now), 'box was restarted at 2026-12-04 09:05.');
    expect(restartedWords('box', null, now: now), 'box was restarted.');
  });
}
