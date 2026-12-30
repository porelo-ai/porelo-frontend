import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_contracts_daemon/vault.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_model.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';

import '../features/step/i_choose_the_command.dart';
import '../features/support/tiles.dart';
import '../features/support/world.dart';
import '../support/entry_process.dart';
import '../support/kept_host.dart';
import '../support/said.dart' as answers;
import '../support/take_off_answers.dart';

/// A machine reached over ssh, the one kind Porelo is stopped on from here.
const _overSsh = Machine(
  name: 'elsewhere',
  socketPath: '/unused/elsewhere.sock',
  host: 'runner@elsewhere.example.org',
  remoteSocket: '/run/user/1000/porelo/porelod.sock',
);

HostHolds get _restarted => HostHolds(
  holds: [StartsHold(kind: 'restart', id: 'r-1', since: DateTime.now().toUtc().toIso8601String())],
  restartedAt: DateTime.now().subtract(const Duration(minutes: 5)),
);

/// One of the world's tasks, stopped by a restart and waiting for Go on.
Task _heldTask(String name, String project) => Task.from(
  answers.said(contract.Task.fromJson, <String, dynamic>{
    ...wire(World.aTask(name, project)),
    'running': false,
    'afterRestart': 'HELD',
  }),
);

Finder get _signal => find.byKey(const Key('machine-signal'));
Finder _says(String words) => find.descendant(of: _signal, matching: find.text(words));

Future<void> _page(WidgetTester tester, {String? machine}) =>
    toTheMachinesPage(tester, machine ?? World.machines.current.name);

void main() {
  for (final width in [390.0, 1280.0]) {
    // Harm: a person whose machine was restarted reads health and buttons first, and their work waits unseen.
    testWidgets('work a restart holds is named above everything that can be pressed: $width', (tester) async {
      await World.startBackend([...World.work, _heldTask('porelo-checkout-held', 'checkout')]);
      World.backend.sayHolds(_restarted);
      await World.startApp(tester);
      tester.view.physicalSize = Size(width, 1400);
      await World.settle(tester);
      await _page(tester);
      final task = find.byKey(const ValueKey('machine-held porelo-checkout-held'));
      expect(task, findsOneWidget);
      final at = tester.getTopLeft(task).dy;
      expect(at, lessThan(tester.getTopLeft(_signal).dy));
      expect(at, lessThan(tester.getTopLeft(find.byKey(const Key('host-go-on'))).dy));
      expect(at, lessThan(tester.getTopLeft(find.byKey(const Key('machine.panic'))).dy));
      // The task no restart took waits for nothing.
      expect(find.byKey(const ValueKey('machine-held porelo-checkout-shell')), findsNothing);
      expect(_says('Work is held'), findsOneWidget);
    });
  }

  // Harm: a path that names the person's account on the machine stands on every picture taken of the page.
  testWidgets('the socket and the read times stand only behind the information button', (tester) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    final socket = World.machines.current.socketPath;
    expect(socket, isNotEmpty);
    await _page(tester);
    expect(find.textContaining(socket), findsNothing);
    expect(find.textContaining('Last read'), findsNothing);
    await World.tapInView(tester, 'machine-details-open');
    expect(find.textContaining(socket), findsOneWidget);
    expect(find.text('Last read'), findsOneWidget);
    await tester.tap(find.byKey(const Key('machine-details-close')));
    await World.settle(tester);
    expect(find.textContaining(socket), findsNothing);
  });

  // Harm: a machine that went away is still called ready, its vault open and its figures as of now.
  testWidgets('a machine that stopped answering is said to be, with its figures as the last known', (tester) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    await _page(tester);
    expect(_says('Ready to work'), findsOneWidget);
    expect(find.byKey(const Key('machine-start-work')), findsOneWidget);

    World.backend.absent = const Disconnected('the line went away');
    World.backend.lose();
    await World.settle(tester);
    expect(_says('Not answering'), findsOneWidget);
    expect(_says('Ready to work'), findsNothing);
    expect(find.text('Last known. It may have changed since.'), findsOneWidget);
    expect(find.byKey(const Key('machine-start-work')), findsNothing);
    expect(find.byKey(const Key('machine.panic')), findsNothing);
    expect(find.byKey(const Key('machine.clear')), findsNothing);

    // Harm: Try again reads a connection that is gone and never makes a new one.
    World.backend.absent = null;
    await World.tapInView(tester, 'machine-signal-action');
    expect(World.fleet.reachability, Reachability.connected);
    expect(_says('Ready to work'), findsOneWidget);
  });

  // Harm: the window knows that the distribution is stopped, and the page says only that nothing is known.
  testWidgets('a stopped machine is said to be stopped, also while it is tried, until it answers', (tester) async {
    const words = 'Ubuntu-26.04 is stopped. Start it from its machine page. Its files and settings stay.';
    await World.startBackend(World.work);
    await World.startApp(tester);
    await _page(tester);
    World.backend.absent = const NotNow(words, stopped: true);
    World.backend.lose();
    await World.settle(tester);
    await World.fleet.connect(onItsOwn: true);
    await World.settle(tester);
    expect(_says('Stopped'), findsOneWidget);
    expect(_says(words), findsOneWidget);
    expect(_says('Not answering'), findsNothing);
    expect(find.descendant(of: _signal, matching: find.text('Try again')), findsOneWidget);

    final answer = World.backend.answersLater = Completer<void>();
    final again = World.fleet.connect(onItsOwn: true);
    await tester.pump();
    expect(World.fleet.reachability, Reachability.connecting);
    expect(_says('Stopped'), findsOneWidget);
    expect(_says(words), findsOneWidget);
    answer.complete();
    await again;
    World.backend.answersLater = null;

    // Harm: a machine away for another reason is still called stopped, and a person starts what runs.
    World.backend.absent = const Disconnected('the line went away');
    await World.fleet.connect(onItsOwn: true);
    await World.settle(tester);
    expect(_says('Not answering'), findsOneWidget);
    expect(_says('This window cannot reach it. Whether its work goes on is not known.'), findsOneWidget);

    World.backend.absent = null;
    await World.fleet.connect(onItsOwn: true);
    await World.settle(tester);
    expect(_says('Ready to work'), findsOneWidget);
    expect(World.fleet.notNow, isNull);
  });

  // Harm: Check again reads the health alone, and the page goes on calling a vault open that was shut meanwhile.
  testWidgets('Check again reads the health, the work and the vault of its machine', (tester) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    await _page(tester);
    final health = World.backend.healthAsked;
    final store = World.backend.storeAsked.length;
    expect(health, greaterThan(0), reason: 'the page reads the health it speaks of when it is opened');
    World.backend.theStoreIs = VaultState.from(
      answers.said(contract.CredentialsAnswer.fromJson, const {
        'vault': '/unused',
        'exists': true,
        'readable': false,
        'credentials': <Object>[],
      }),
    );
    await World.tapInView(tester, 'machine-signal-action');
    expect(World.backend.healthAsked, greaterThan(health));
    expect(World.backend.storeAsked.length, greaterThan(store));
    expect(_says('The vault is shut'), findsOneWidget);
    expect(find.byKey(const Key('machine-start-work')), findsNothing);
  });

  // Harm: stopping or clearing a machine happens at the first press.
  testWidgets('stopping everything and clearing ask first, and the safe answer changes nothing', (tester) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    await _page(tester);
    await World.tapInView(tester, 'machine.panic');
    expect(find.byType(Dialog), findsOneWidget);
    await tester.tap(find.byKey(const Key('leave-it-running')));
    await World.settle(tester);
    expect(find.byType(Dialog), findsNothing);
    await World.tapInView(tester, 'machine.clear');
    expect(find.byKey(const Key('clearing-dialog')), findsOneWidget);
    await tester.tap(find.byKey(const Key('clearing-close')));
    await World.settle(tester);
    expect(find.byKey(const Key('clearing-dialog')), findsNothing);
    expect(World.fleet.tasks.where((task) => task.running), isNotEmpty);
  });

  // Harm: a person clears a machine on a question that names fewer tasks than go, or hides that commits nobody has
  // reviewed are lost.
  testWidgets('clearing names every task, project and image that goes, and who holds commits nobody reviewed', (
    tester,
  ) async {
    await World.startBackend(World.work);
    World.backend.clearRefusesUnforced = true;
    await World.startApp(tester);
    await _page(tester);
    await World.tapInView(tester, 'machine.clear');
    for (final said in [
      'This goes, on ${World.machines.current.name}:',
      '4 tasks with their workspaces, 3 of them running: porelo-checkout-shell, porelo-checkout-migrate, '
          'porelo-billing-shell, porelo-billing-audit',
      'the copies of 3 projects: checkout, unrecorded, billing',
      '2 images: porelo/checkout, porelo/billing',
      "Porelo's settings for this machine, and what it keeps of your account's messages",
      'The vault, its keys and what is installed stay. So does the project default, without its tasks.',
    ]) {
      expect(find.text(said), findsOneWidget, reason: said);
    }
    expect(
      find.textContaining(
        'One task holds commits nobody has reviewed: porelo-checkout-migrate. Clearing throws them away.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('force'), findsNothing, reason: 'that is a word of the console');
    expect(find.textContaining('still up'), findsNothing, reason: 'the list says which tasks run');
    expect(World.backend.clears.every((each) => each.dryRun), isTrue, reason: 'nothing is gone before the answer');
    await tester.tap(find.byKey(const Key('clearing-go')));
    await World.settle(tester);
    expect(World.backend.clears.last, (project: null, dryRun: false, force: true));
  });

  // Harm: work handed in while the question stands is thrown away by a yes that was given to something else.
  testWidgets('a clearing whose warning changed while it was read removes nothing and asks anew', (tester) async {
    await World.startBackend(World.work);
    World.backend.clearRefusesUnforced = true;
    await World.startApp(tester);
    await _page(tester);
    await World.tapInView(tester, 'machine.clear');
    World.backend.bringsUp(World.aTask('porelo-billing-late', 'billing'));
    await tester.tap(find.byKey(const Key('clearing-go')));
    await World.settle(tester);
    expect(find.byKey(const Key('clearing-changed')), findsOneWidget);
    expect(find.textContaining('porelo-billing-late'), findsWidgets);
    expect(World.backend.clears.every((each) => each.dryRun), isTrue);
  });

  // Harm: a machine this window only watched keeps Porelo for good: nothing here says how it comes off again.
  testWidgets('a machine that was only watched until now offers to take Porelo off it', (tester) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    await World.machines.add(_overSsh);
    await World.settle(tester);
    await _page(tester, machine: _overSsh.name);
    expect(
      find.descendant(
        of: find.byKey(const Key('machine-dangers')),
        matching: find.text('Take Porelo off this machine'),
      ),
      findsOneWidget,
    );
    expect(tester.widget<OutlinedButton>(find.byKey(const Key('machine.takeDown'))).onPressed, isNotNull);
  });

  // Harm: the way back for a lost server goes with Porelo, and only a machine that has one says so.
  testWidgets('only a server set up here says what becomes of its identity', (tester) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    await World.settings.rememberHostUp('orchard', signedSetup);
    const server = Machine(
      name: 'orchard',
      kind: 'host',
      hostProject: 'orchard',
      host: 'anna@203.0.113.7',
      remoteSocket: '/run/user/1000/porelo/porelod.sock',
      socketPath: '/unused/o.sock',
    );
    World.startAsRoot = (command) async => EntryProcess(command)
      ..rawLine(settledAnswer)
      ..end(0);
    for (final (machine, names) in [(server, findsOneWidget), (_overSsh, findsNothing)]) {
      await World.machines.add(machine);
      await World.settle(tester);
      await _page(tester, machine: machine.name);
      await World.tapInView(tester, 'machine.takeDown');
      // The way to a server writes files, which the test's own clock does not wait for.
      for (var tries = 0; tries < 50 && find.text('This is lost for good').evaluate().isEmpty; tries++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await World.settle(tester);
      }
      expect(find.text('This is lost for good'), findsOneWidget);
      expect(find.textContaining('The server’s identity'), names);
      await World.tapInView(tester, 'take-off-close');
    }
  });

  // Harm: the row of another account stays on the list of a machine Porelo is off, and complains for good.
  testWidgets('taking Porelo off a machine takes the rows of its other accounts too, and names them', (tester) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    const rowan = Machine(
      name: 'elsewhere as rowan',
      socketPath: '/unused/rowan.sock',
      host: 'rowan@elsewhere.example.org',
      remoteSocket: '/run/user/1001/porelo/porelod.sock',
    );
    const another = Machine(
      name: 'another',
      socketPath: '/unused/another.sock',
      host: 'runner@another.example.org',
      remoteSocket: '/run/user/1000/porelo/porelod.sock',
    );
    for (final machine in [_overSsh, rowan, another]) {
      await World.machines.add(machine);
    }
    World.startAsRoot = (command) async => EntryProcess(command)
      ..rawLine(settledAnswer)
      ..end(0);
    await World.settle(tester);
    await _page(tester, machine: _overSsh.name);
    await World.tapInView(tester, 'machine.takeDown');
    expect(find.text('•  This machine’s entry for the account rowan, in this window’s list'), findsOneWidget);
    expect(find.textContaining('This machine’s entry for the account'), findsOneWidget);
    await World.tapInView(tester, 'take-off-go');
    expect(find.byKey(const Key('take-off-done')), findsOneWidget);
    final names = [for (final each in World.machines.all) each.name];
    expect(names, isNot(anyElement(startsWith('elsewhere'))));
    expect(names, contains('another'));
  });

  // Harm: a person who takes Porelo off is told behind the dialog that the machine is broken and needs them; or, where
  // that stopped, is not told of a machine that really went silent.
  testWidgets('a machine Porelo is being taken off is not told as silent, and after a stop it is again', (
    tester,
  ) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    await World.machines.add(_overSsh);
    final ran = <EntryProcess>[];
    World.startAsRoot = (command) async {
      final process = EntryProcess(command);
      ran.add(process);
      if (ran.length == 1) {
        process
          ..rawLine(settledAnswer)
          ..end(0);
      }
      return process;
    };
    await World.settle(tester);
    await _page(tester, machine: _overSsh.name);
    String counted() {
      final badge = tester.widget<Badge>(find.byKey(const Key('needing-count-badge'), skipOffstage: false));
      return badge.isLabelVisible ? (badge.label! as Text).data! : '0';
    }

    final before = counted();
    await World.tapInView(tester, 'machine.takeDown');
    await World.tapInView(tester, 'take-off-go');
    World.elsewhere.absent = const Disconnected('the line went away');
    World.elsewhere.lose();
    await tester.pump(const Duration(seconds: 1));
    await World.settle(tester);
    expect(ran, hasLength(2), reason: 'it still runs');
    expect(_says('Porelo is being taken off'), findsOneWidget);
    expect(_says('If this fails, the window connects to it again.'), findsOneWidget);
    expect(find.textContaining('Not answering', skipOffstage: false), findsNothing);
    expect(find.textContaining('does not stand', skipOffstage: false), findsNothing);
    expect(counted(), before);
    expect(World.machines.watching(_overSsh), isNull, reason: 'nothing is asked of it');

    ran.last
      ..say('the power went\n')
      ..end(1);
    await tester.pump(const Duration(seconds: 1));
    await World.settle(tester);
    expect(find.byKey(const Key('take-off-problem')), findsOneWidget);
    expect(_says('Not answering'), findsOneWidget);
    expect(counted(), isNot(before));
  });

  // Harm: the page says twice that a machine that went away is not known, once in a sentence about a restart.
  testWidgets('a machine that does not answer says so once', (tester) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    await _page(tester);
    World.backend.absent = const Disconnected('the line went away');
    World.backend.lose();
    await World.settle(tester);
    expect(find.textContaining('not known'), findsOneWidget);
  });

  // Harm: an action the page no longer shows is found in the finder, which leads to a page without it: it can be run
  // nowhere.
  testWidgets('what only the finder offers runs from it', (tester) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    await World.machines.add(_overSsh);
    await World.settle(tester);
    await _page(tester, machine: _overSsh.name);
    await iChooseTheCommand(tester, 'Stop Porelo on this machine');
    expect(find.byType(Dialog), findsOneWidget, reason: 'the finder opens the question itself');
    await tester.tapAt(const Offset(2, 2));
    await World.settle(tester);

    final asked = World.elsewhere.healthAsked;
    await iChooseTheCommand(tester, 'Check whether this machine can run anything');
    expect(World.elsewhere.healthAsked, greaterThan(asked));
    expect(World.shell.place.machineSection, MachineSection.health);
  });

  // Harm: a window that kept its old place comes up on a page that is no more, or on nothing.
  testWidgets('the place of the former managing page opens the machine itself', (tester) async {
    await World.startBackend(World.work);
    await World.startApp(tester);
    final machine = World.machines.current;
    await tester.pump();
    World.shell.choosePlace(ShellPlace(Section.machine, machine: machine, machineSection: MachineSection.managing));
    await World.settle(tester);
    expect(_signal, findsOneWidget);
    expect(find.text('Managing this machine'), findsNothing);
  });
}
