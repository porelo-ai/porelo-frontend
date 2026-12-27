import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_model.dart';

import '../features/support/world.dart';

Finder get _first => find.byKey(const ValueKey('first-step machine'));
Finder _says(String words) => find.descendant(of: _first, matching: find.text(words));
Finder get _setUp => find.byKey(const Key('first-add-machine'));
Finder get _tryAgain => find.byKey(const Key('first-try-again'));

/// The first step on *Work* while no machine is connected.
void main() {
  Future<void> away(WidgetTester tester, Disconnected why, {bool installed = true}) async {
    World.poreloIsInstalledHere = installed;
    World.backend.absent = why;
    await World.fleet.connect(onItsOwn: true);
    await World.settle(tester);
  }

  // Harm: a person whose only machine is stopped is led to set up another one.
  testWidgets('a stopped machine is named with how to start it, and no setup is offered', (tester) async {
    await World.startBackend(const <Task>[]);
    World.backend.absent = const NotNow('It is stopped.', stopped: true);
    await World.startApp(tester);
    // Known by its reason alone: it never answered this window, and no Porelo is on this computer.
    await away(tester, const NotNow('It is stopped.', stopped: true), installed: false);
    final name = World.machines.current.name;
    expect(World.fleet.answered, isFalse);
    expect(_says('A machine'), findsOneWidget);
    expect(_says('$name is stopped. Start it, for example from the Start menu.'), findsOneWidget);
    expect(_setUp, findsNothing);
    expect(tester.widget<FilledButton>(_tryAgain).onPressed, isNotNull);

    // Harm: the setup comes back for a moment at each of the window's own tries.
    final answer = World.backend.answersLater = Completer<void>();
    final trying = World.fleet.connect(onItsOwn: true);
    await tester.pump();
    expect(World.fleet.reachability, Reachability.connecting);
    expect(_says('$name is stopped. Start it, for example from the Start menu.'), findsOneWidget);
    expect(_setUp, findsNothing);
    // Harm: the button grays out at each of those tries, so it flickers every few seconds.
    expect(tester.widget<FilledButton>(_tryAgain).onPressed, isNotNull);
    answer.complete();
    await trying;
    await World.settle(tester);

    World.backend
      ..answersLater = null
      ..absent = null;
    await World.tapInView(tester, 'first-try-again');
    await World.settle(tester);
    expect(World.fleet.reachability, Reachability.connected);
    expect(find.descendant(of: _first, matching: find.byIcon(Icons.check)), findsOneWidget);
    expect(_tryAgain, findsNothing);
    expect(_setUp, findsNothing);
  });

  // Harm: on Linux a daemon that is stopped reads as a computer without Porelo.
  testWidgets('a machine away for another reason is said not to answer, and no setup is offered', (tester) async {
    await World.startBackend(const <Task>[]);
    World.backend.absent = const Disconnected('Connection refused');
    await World.startApp(tester);
    await away(tester, const Disconnected('Connection refused'));
    expect(World.fleet.answered, isFalse);
    expect(_says('${World.machines.current.name} does not answer.'), findsOneWidget);
    expect(_tryAgain, findsOneWidget);
    expect(_setUp, findsNothing);
  });

  // Harm: a computer without Porelo is told that a machine does not answer, and has no way to set one up.
  testWidgets('a computer without Porelo is offered to set up a machine', (tester) async {
    await World.startBackend(const <Task>[]);
    World.backend.absent = const Disconnected('No such file or directory');
    await World.startApp(tester);
    await away(tester, const Disconnected('No such file or directory'), installed: false);
    expect(_says('Where work runs: a server of your organization, or a machine you reach over ssh.'), findsOneWidget);
    expect(_setUp, findsOneWidget);
    expect(find.byKey(const Key('first-set-up-here')), findsNothing, reason: 'nothing here sets this computer up');
    expect(_tryAgain, findsNothing);
  });
}
