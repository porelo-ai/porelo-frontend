import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/fleet_model.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/app/wsl.dart';

import '../features/support/world.dart';
import '../support/lima.dart';
import '../support/lima_stand_in.dart';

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
    expect(_says('$name is stopped. Start it from its machine page.'), findsOneWidget);
    expect(_setUp, findsNothing);
    expect(tester.widget<FilledButton>(_tryAgain).onPressed, isNotNull);

    // Harm: the setup comes back for a moment at each of the window's own tries.
    final answer = World.backend.answersLater = Completer<void>();
    final trying = World.fleet.connect(onItsOwn: true);
    await tester.pump();
    expect(World.fleet.reachability, Reachability.connecting);
    expect(_says('$name is stopped. Start it from its machine page.'), findsOneWidget);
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

  /// Leaves [here] as the only machine, stopped, and opens *Work*.
  Future<void> onlyThisOneStopped(WidgetTester tester, Machine here) async {
    World.backend.absent = const Disconnected('Nothing answers here.');
    await World.machines.add(here);
    await World.settle(tester);
    for (final each in World.machines.all.toList()) {
      if (each.name != here.name) await World.machines.forget(each);
    }
    await World.settle(tester);
    World.shell.goTo(Section.work);
    await World.settle(tester);
  }

  void saysThatItIsStopped(WidgetTester tester, String noun) {
    final card = find.byKey(const Key('work-vm-stopped'));
    expect(find.descendant(of: card, matching: find.text('The $noun is stopped')), findsOneWidget);
    expect(find.descendant(of: card, matching: find.text('Start the $noun')), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byKey(const Key('machine.startVm'))).onPressed, isNotNull);
    expect(find.byKey(const Key('work-none')), findsNothing);
    expect(tester.widget<Text>(find.byKey(const Key('work-list-subtitle'))).data, 'The $noun is stopped');
    final row = find.byKey(const ValueKey('rail work'));
    expect(find.descendant(of: row, matching: find.text('Stopped')), findsOneWidget);
    expect(find.byKey(const Key('rail-work-count')), findsNothing);
  }

  // Harm: a person who stopped the VM reads that there is no work yet, though its work only waits in it.
  testWidgets('on a Mac, Work says that the VM is stopped and starts it', (tester) async {
    final before = desk;
    final home = Directory.systemTemp.createTempSync('porelo-lima-');
    desk = MacDesk({...Platform.environment, 'HOME': home.path, 'XDG_CACHE_HOME': '${home.path}/.cache'});
    addTearDown(() {
      desk = before;
      Machine.thisComputersVm = null;
      World.lima = null;
      home.deleteSync(recursive: true);
    });
    World.lima =
        (LimaStandIn(home.path)
              ..porelo = true
              ..isSetUp = true
              ..daemon = true
              ..status['porelo'] = 'Stopped'
              ..configs['porelo'] = {'memory': '8GiB'})
            .lima;
    await World.startBackend(World.work);
    await World.startApp(tester);
    await onlyThisOneStopped(tester, Machine.lima(name: 'Porelo', vm: 'porelo', hostKey: FakeLima.key));
    saysThatItIsStopped(tester, 'VM');

    // Harm: work on another machine is hidden behind the VM that is stopped.
    World.backend.absent = null;
    await World.machines.add(const Machine(name: 'server', socketPath: '/run/user/1000/porelo/porelod.sock'));
    await World.settle(tester);
    expect(find.byKey(const Key('work-vm-stopped')), findsNothing);
    expect(find.byKey(const Key('rail-work-count')), findsOneWidget);
  });

  // Harm: on Windows the same page speaks of a VM, which a person there never made.
  testWidgets('on Windows, Work says that the distribution is stopped and starts it', (tester) async {
    final before = desk;
    desk = Desk.of('windows', const {
      'SystemRoot': r'C:\Windows',
      'APPDATA': r'C:\Users\alice\AppData\Roaming',
      'LOCALAPPDATA': r'C:\Users\alice\AppData\Local',
      'USERPROFILE': r'C:\Users\alice',
    });
    addTearDown(() {
      desk = before;
      Machine.thisComputersDistribution = null;
      World.wsl = null;
    });
    World.wsl = Wsl(
      run: (arguments) async => (
        code: 0,
        printed: utf8.encode(switch (arguments) {
          ['-l', '-q'] => 'Ubuntu',
          ['-l', '-v'] => '  NAME  STATE  VERSION\n* Ubuntu  Stopped  2',
          _ => '',
        }),
      ),
    );
    await World.startBackend(World.work);
    await World.startApp(tester, distribution: 'Ubuntu');
    await onlyThisOneStopped(
      tester,
      const Machine(name: 'Ubuntu', socketPath: '', kind: 'wsl', distribution: 'Ubuntu'),
    );
    saysThatItIsStopped(tester, 'distribution');
  });
}
