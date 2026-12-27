import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/desk.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/organization_source.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/ui/lima_machine.dart';

import '../features/support/tiles.dart';
import '../features/support/world.dart';
import '../support/organization_fixtures.dart';

/// This computer without a Porelo of its own, on Windows and on a Mac.
void main() {
  Future<Machine> start(WidgetTester tester, String system, {OrganizationSource? source}) async {
    final before = desk;
    desk = Desk.of(system, {
      'HOME': '/Users/alice',
      'USERPROFILE': r'C:\Users\alice',
      'APPDATA': r'C:\Users\alice\AppData\Roaming',
      'LOCALAPPDATA': r'C:\Users\alice\AppData\Local',
    });
    addTearDown(() => desk = before);
    await World.startBackend(const <Task>[]);
    World.backend.absent = const Disconnected('Nothing answers here.');
    // Neither system has a runtime directory, so this computer has no socket to name.
    final runtime = Backend.runtimeDirectory;
    Backend.runtimeDirectory = null;
    addTearDown(() => Backend.runtimeDirectory = runtime);
    await World.startApp(tester, poreloInstalled: false, organizationSource: source);
    await World.settle(tester);
    return World.machines.all.first;
  }

  for (final (system, offer) in [('windows', 'signal.wsl'), ('macos', 'signal.lima')]) {
    // Harm: a newcomer reads that work needs a server, though the app can set Porelo up on the computer they sit at.
    testWidgets('on $system the first step leads to the page that sets this computer up', (tester) async {
      await start(tester, system);
      World.shell.goTo(Section.work);
      await World.settle(tester);
      expect(find.byKey(const Key('first-add-machine')), findsOneWidget);
      await World.tapInView(tester, 'first-set-up-here');
      expect(find.byKey(Key(offer)), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing, reason: 'the button starts nothing itself');
    });
  }

  for (final system in ['windows', 'macos']) {
    // Harm: a person without a Porelo here is told again and again that their own computer does not answer.
    testWidgets('on $system it is not silent, not counted and not offered for work', (tester) async {
      final here = await start(tester, system);
      expect(World.machines.lacksPorelo(here), isTrue);

      World.shell.goTo(Section.attention);
      await World.settle(tester);
      expect(find.textContaining('does not answer'), findsNothing);
      expect(find.textContaining('not answering'), findsNothing);
      expect(find.textContaining('cannot be reached'), findsNothing);

      World.shell.goTo(Section.work);
      await World.settle(tester);
      expect(
        find.text('Where work runs: this computer, a server of your organization, or a machine you reach over ssh.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('first-try-again')), findsNothing);

      await toThePlace(tester, 'machines');
      expect(find.byTooltip('No Porelo'), findsOneWidget);
      expect(find.textContaining('not read'), findsNothing);
      expect(projectsOnMachine(World.machines, here), isEmpty, reason: 'not even Default, which its Porelo would have');
    });

    // Harm: a person who chose no organization yet reads that their projects are unknown, though there are none.
    testWidgets('on $system the projects are none where no organization is chosen, and unknown where it is not read', (
      tester,
    ) async {
      final source = FixtureOrganization(organizationFor('mia'))
        ..refuseReads = const OrganizationRefused('No organization', reason: 'no-organization');
      await start(tester, system, source: source);
      String? count() => tester.widget<Text>(find.byKey(const Key('rail-projects-count'))).data;
      expect(count(), '0');
      source.refuseReads = const OrganizationRefused('The forge does not answer.');
      World.shell.goTo(Section.machines);
      await tester.tap(find.text('Refresh').first);
      await World.settle(tester);
      expect(count(), '?');
    });

    // Harm: Central forges and the finder ask the Porelo that is not there, and say that it does not answer.
    testWidgets('on $system neither Central forges nor the finder asks it', (tester) async {
      await start(tester, system);
      World.shell.goTo(Section.forges);
      await World.settle(tester);
      expect(find.textContaining('not answering'), findsNothing);
      expect(find.textContaining('not read'), findsNothing);
      expect(find.textContaining('does not answer'), findsNothing);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await World.settle(tester);
      await tester.enterText(find.byKey(const Key('command-query')), 'this machine');
      await World.settle(tester);
      expect(find.text('Start Porelo on this machine'), findsNothing);
      expect(find.text('Stop everything on this machine'), findsNothing);
    });

    // Harm: what was started for the daemon's settings waits for ever where there is no daemon.
    testWidgets('on $system nothing waits for the limits of a daemon that is not there', (tester) async {
      await start(tester, system);
      var asked = false;
      unawaited(World.machines.untilLocalLimitsAsked().then((_) => asked = true));
      World.machines.settingsAskedWithoutPorelo();
      await World.settle(tester);
      expect(asked, isTrue);
    });

    // Harm: the page offers what no Porelo here can do, or on a Mac a WSL there is none of.
    testWidgets('on $system its page says so, with a way to one only where there is one', (tester) async {
      final here = await start(tester, system);
      World.shell.openMachine(here);
      await World.settle(tester);
      expect(find.text('This computer has no Porelo'), findsOneWidget);
      // The menu, the path and the heading name one and the same.
      expect(find.text('this machine'), findsNothing);
      expect(find.text('this computer'), findsAtLeast(3));
      expect(find.textContaining('Work runs on the machines you add.'), findsOneWidget);
      expect(
        find.descendant(of: find.byKey(const Key('machine-menu')), matching: find.byType(IconButton)),
        findsNothing,
      );
      const ways = {'windows': 'Set it up in WSL…', 'macos': 'Set it up in a Lima VM…'};
      for (final MapEntry(key: on, value: way) in ways.entries) {
        expect(find.text(way), on == system ? findsOneWidget : findsNothing);
      }
      await tester.tap(find.text(ways[system]!));
      await World.settle(tester);
      final dialog = find.byType(AlertDialog);
      final title = ways[system]!.replaceFirst('…', '');
      expect(find.descendant(of: dialog, matching: find.text(title)), findsOneWidget);
      expect(find.descendant(of: dialog, matching: find.text('Watch another machine')), findsNothing);
      // Harm: a newcomer is asked for a name and does not know which one, or typing adds to the one proposed.
      final name = tester.widget<TextField>(find.byKey(const Key('machine-name')));
      expect(name.controller!.text, 'Porelo');
      expect(name.controller!.selection.textInside(name.controller!.text), name.controller!.text);
      expect(name.focusNode!.hasFocus, isTrue, reason: 'typing replaces the name');
      expect(
        find.text(
          'The ${system == 'macos' ? 'VM' : 'WSL distribution'} is listed under this name in My machines. '
          'Any name will do.',
        ),
        findsOneWidget,
      );
      if (system != 'macos') return;
      // Beyond the first page: that of this very way, and not that of a server over ssh.
      await tester.enterText(find.byKey(const Key('machine-name')), 'my VM');
      await World.settle(tester);
      await tester.tap(find.byKey(const Key('wizard-next')));
      await World.settle(tester);
      expect(find.byType(LimaSteps), findsOneWidget);
    });
  }

  // Harm: the name proposed is refused, since a machine on the list has it.
  testWidgets('the name proposed is the next one free', (tester) async {
    await start(tester, 'macos');
    for (final name in ['Porelo', 'Porelo 2']) {
      await World.machines.add(Machine(name: name, socketPath: '/tmp/${Machine.slug(name)}.sock'));
    }
    World.shell.openMachine(World.machines.all.first);
    await World.settle(tester);
    await World.tapInView(tester, 'signal.lima');
    expect(tester.widget<TextField>(find.byKey(const Key('machine-name'))).controller!.text, 'Porelo 3');
  });

  // Harm: most people run no Porelo on the computer the window runs on, and are told that it went silent.
  testWidgets('on Linux it is not said to be unreachable, before and after another try', (tester) async {
    await World.startBackend(const <Task>[]);
    World.backend.absent = const Disconnected('Nothing answers here.');
    await World.startApp(tester, poreloInstalled: false);
    World.shell.goTo(Section.attention);
    await World.settle(tester);
    expect(World.machines.lacksPorelo(World.machines.current), isTrue);
    expect(find.textContaining('cannot be reached'), findsNothing);
    await World.fleet.connect(onItsOwn: true);
    await World.settle(tester);
    expect(find.textContaining('cannot be reached'), findsNothing);
  });

  // Harm: a server forwarded without a socket of its own is taken for this computer, and local work goes to it.
  test('a server is never this computer, whatever it is called', () {
    final runtime = Backend.runtimeDirectory;
    Backend.runtimeDirectory = null;
    addTearDown(() => Backend.runtimeDirectory = runtime);
    expect(Machine.local().isHere, isTrue);
    expect(Machine(name: Machine.local().name, socketPath: '', kind: 'host', host: 'orchard').isHere, isFalse);
  });

  // Harm: a stopped Porelo is taken for none, so the person is told to add a machine instead of starting it.
  testWidgets('one that is stopped, or answered before, has a Porelo', (tester) async {
    await World.startBackend(const <Task>[]);
    await World.startApp(tester);
    World.poreloIsInstalledHere = false;
    expect(World.machines.lacksPorelo(World.machines.current), isFalse, reason: 'it answers');
    World.backend.absent = const Disconnected('Gone.');
    await World.fleet.connect(onItsOwn: true);
    expect(World.machines.lacksPorelo(World.machines.current), isFalse, reason: 'it answered before');
  });
}
