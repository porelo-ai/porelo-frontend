import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/app/shown_address.dart';
import 'package:porelo_frontend/src/ui/command_menu.dart';
import 'package:porelo_frontend/src/ui/own_project_page.dart';

import '../features/support/world.dart';
import '../support/said.dart';

const _second = Machine(name: 'elsewhere', socketPath: '/unused');

/// The page of `notes`, which lies on a second machine, while the first one is selected.
Future<void> _open(WidgetTester tester) async {
  await World.startBackend(World.work);
  await World.startApp(tester);
  World.elsewhere.theProjectsItHas = [
    Project.from(
      said(contract.Project.fromJson, const {
        'name': 'notes',
        'file': '/srv/notes/project.yml',
        'repositories': [
          {'name': 'notes', 'own': true},
          {'name': 'app', 'upstream': 'https://robin:s3cret@forge.example.org/robin/notes-app.git'},
          {'name': 'server'},
        ],
      }),
    ),
  ];
  await World.machines.add(_second);
  await World.settle(tester);
  final first = World.machines.all.first;
  World.shell.openProject(_second, 'notes');
  World.machines.select(first);
  await World.settle(tester);
}

bool _menuOpens(WidgetTester tester, String key) => tester.widget<CommandMenu>(find.byKey(Key(key))).enabled;

void main() {
  // Harm: a token written into a repository's address is shown on the screen, or a missing address reads as one.
  testWidgets('each repository stands with its address, without what signs in there', (tester) async {
    await _open(tester);
    Finder inRow(String repository, String words) =>
        find.descendant(of: find.byKey(Key('repository $repository')), matching: find.text(words));
    expect(inRow('app', 'forge.example.org/robin/notes-app'), findsOneWidget);
    expect(find.textContaining('s3cret'), findsNothing);
    expect(inRow('server', 'elsewhere does not give its address'), findsOneWidget);
    expect(find.byKey(const Key('repository notes')), findsNothing, reason: 'its own holds its file, no work');
    expect(find.text('Repositories (2)'), findsOneWidget);
  });

  // Harm: an address with a token in a form not thought of reaches the screen.
  test('an address is shown without its scheme, its suffix and whoever signs in', () {
    expect(shownRepositoryAddress('https://token@github.com/robin/app.git'), 'github.com/robin/app');
    expect(shownRepositoryAddress('https://robin:a@b@github.com/robin/app'), 'github.com/robin/app');
    expect(shownRepositoryAddress('https://github.com/robin/app?token=s3cret#s3cret'), 'github.com/robin/app');
    expect(shownRepositoryAddress('ssh://robin:s3cret@github.com/robin/app'), 'ssh://github.com/robin/app');
    expect(shownRepositoryAddress('https://s3#cret@github.com/robin/app'), addressNotShown);
    expect(shownRepositoryAddress(''), isNull);
  });

  // Harm: the page offers what a page without tasks and environments cannot show the end of.
  testWidgets('its menu leaves out its work and its environment, and keeps the rest', (tester) async {
    await _open(tester);
    final ids = tester.widget<CommandMenu>(find.byKey(const Key('project-menu'))).commands.map((each) => each.id);
    expect(ids, isNot(contains('project.itsWork')));
    expect(ids, isNot(contains('project.prepare')));
    expect(ids, containsAll(['work.start', 'gate.open', 'project.sync', 'project.clear', 'project.delete']));
  });

  // Harm: with its machine away the project's page is gone, or a menu there asks a machine that does not answer.
  testWidgets('while its machine does not answer the page stays, its menus locked with the reason', (tester) async {
    await _open(tester);
    expect(_menuOpens(tester, 'project-menu'), isTrue);
    expect(_menuOpens(tester, 'repository-menu app'), isTrue);

    // Only the button connects again here, never the machine's own retry.
    World.machines.of(_second).pauseAutomaticRetry();
    World.elsewhere.absent = const Disconnected('gone');
    World.elsewhere.lose();
    await World.settle(tester);
    expect(find.byKey(const ValueKey('own-project elsewhere/notes')), findsOneWidget);
    expect(find.byKey(const Key('repository app')), findsOneWidget, reason: 'the last known rows stay');
    expect(find.text('elsewhere does not answer.'), findsOneWidget);
    expect(_menuOpens(tester, 'project-menu'), isFalse);
    expect(_menuOpens(tester, 'repository-menu app'), isFalse);
    await World.tapInView(tester, 'repository app');
    expect(World.elsewhere.starts, isEmpty);
    expect(find.byKey(const Key('wizard-next')), findsNothing, reason: 'no start is offered either');

    World.elsewhere.absent = null;
    await World.tapInView(tester, 'machine-section-retry');
    expect(find.text('elsewhere does not answer.'), findsNothing);
    expect(_menuOpens(tester, 'project-menu'), isTrue);
  });

  // Harm: a project's page opened while its machine is still being read is left at once, as if the project were gone.
  testWidgets('the page waits for a machine still being read, and goes once the project is gone', (tester) async {
    await _open(tester);
    await World.machines.disconnect(_second);
    final held = World.elsewhere.projectsHeld = Completer<void>();
    final reconnecting = World.machines.reconnect(World.machines.all.singleWhere((each) => each.name == _second.name));
    await World.settle(tester);
    World.shell.openProject(_second, 'notes');
    await World.settle(tester);
    expect(World.shell.section, Section.project);
    expect(find.byKey(const ValueKey('project-not-read-yet elsewhere/notes')), findsOneWidget);
    held.complete();
    await reconnecting;
    await World.settle(tester);
    expect(find.byKey(const ValueKey('own-project elsewhere/notes')), findsOneWidget);

    World.elsewhere.theProjectsItHas = const [];
    await World.machines.of(_second).refresh(quietly: true);
    await World.settle(tester);
    expect(World.shell.section, Section.projects, reason: 'back to the list it was opened from');
  });

  // Harm: a project taken off its machine stays open as the person's own, because work left of it still names it, or a
  // person is sent away while the machine has not said its projects yet.
  testWidgets('work that names a project keeps its page only until the machine says its projects', (tester) async {
    await _open(tester);
    await World.machines.disconnect(_second);
    World.elsewhere
      ..theProjectsItHas = const []
      ..listingProjectsFails = const UnreadableAnswer('not understood');
    await World.machines.reconnect(World.machines.all.singleWhere((each) => each.name == _second.name));
    World.elsewhere.publish([World.aTask('porelo-notes-shell', 'notes')]);
    await World.settle(tester);
    World.shell.openProject(_second, 'notes');
    await World.settle(tester);
    expect(find.byKey(const ValueKey('project-not-read-yet elsewhere/notes')), findsOneWidget);

    World.elsewhere.listingProjectsFails = null;
    await World.machines.of(_second).refresh(quietly: true);
    await World.settle(tester);
    expect(World.machines.of(_second).projects.map((each) => each.name), contains('notes'), reason: 'work names it');
    expect(World.shell.section, Section.projects);
  });
}
