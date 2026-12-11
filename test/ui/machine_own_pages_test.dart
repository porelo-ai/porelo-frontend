import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/ui/command_menu.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_host/porelo_host.dart' as host;
import 'package:porelo_frontend/src/app/host_progress.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/organization_source.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/app/templates.dart';
import 'package:porelo_frontend/src/app/ssh_console.dart';
import 'package:porelo_frontend/src/ui/expandable_list_row.dart';
import 'package:porelo_frontend/src/ui/machine_view.dart' show TemplateRow;
import 'package:porelo_frontend/src/ui/page_explanation.dart';
import 'package:porelo_frontend/src/ui/project_details_page.dart';

import '../features/support/world.dart';
import '../support/organization_fixtures.dart';

Future<void> _tap(WidgetTester tester, String key) => World.tapInView(tester, key);

/// The window with machine `build` from the organization's card, connected, read as [me].
Future<Machine> _withTheCard(
  WidgetTester tester, {
  String me = 'hana',
  String? login,
  FixtureConnections? connections,
  OrganizationHost organizationHost = buildHost,
}) async {
  final source = FixtureOrganization(organizationFor(me, host: organizationHost));
  await World.startApp(
    tester,
    organizationSource: source,
    hostConnections: connections ?? FixtureConnections(['build']),
  );
  final card = host.HostCardSsh(
    name: 'build',
    address: buildHost.address!,
    sshPort: buildHost.port!,
    hostKey: buildHost.hostKey!,
    login: login ?? me,
    publicKey: buildHost.hostKey!,
    webPort: buildHost.webPort,
  );
  final machine = Machine.fromHostCard(card, socketPath: '/unused');
  await World.machines.add(machine);
  await World.settle(tester);
  return machine;
}

/// Machine `build`, whose daemon lists `demo` carried for this person, while the host says it waits for the token.
Future<Machine> _waitingDemo(WidgetTester tester, {FixtureConnections? connections}) async {
  await World.startBackend(World.work);
  World.backend.theProjectsItHas = [
    ...World.backend.theProjectsItHas,
    Project.from(const {
      'name': 'demo',
      'carried': true,
      'repositories': [
        {'name': 'demo'},
      ],
    }),
  ];
  // What `org status` answers for a project put on the machine before its admin gave the token.
  return _withTheCard(
    tester,
    connections: (connections ?? FixtureConnections(['build']))
      ..hostProgress = HostProgress.read('{"projects":[{"project":"demo","state":"waiting-for-token"}]}'),
  );
}

/// Project `demo` with its file, as the machine's Porelo lists it with the host's word on it, [hostState].
Project _demoListed(String hostState) => Project.from({
  'name': 'demo',
  'file': '/srv/demo/project.yml',
  'hostState': hostState,
  'repositories': [
    {
      'name': 'demo',
      'carriedHere': true,
      'hostState': hostState == 'carried' ? 'taken' : hostState,
      if (hostState == 'carried') 'central': 'up-to-date',
    },
  ],
});

void main() {
  // Harm: a person root takes no key from is offered a root shell, or the switch to root opens the person's own line.
  group("the SSH Console's root switch", () {
    Future<void> openConsole(WidgetTester tester, Machine machine) async {
      World.shell.choosePlace(ShellPlace(Section.machine, machine: machine, machineSection: MachineSection.console));
      await World.settle(tester);
    }

    testWidgets("a person listed as the machine's admin switches to root and opens their own login with sudo -i", (
      tester,
    ) async {
      await World.startBackend(World.work);
      final machine = await _withTheCard(tester);
      await openConsole(tester, machine);
      expect(find.byKey(const Key('ssh-console-login')), findsOneWidget, reason: 'hana is listed as build\'s admin');
      await tester.tap(find.descendant(of: find.byKey(const Key('ssh-console-login')), matching: find.text('root')));
      await World.settle(tester);
      await _tap(tester, 'ssh-console-open');
      expect(World.terminals.last.command, sshConsoleCommand(machine, asRoot: true), reason: 'the switch opens root');
      expect(World.terminals.last.command.sublist(World.terminals.last.command.length - 2), [
        'build',
        'sudo -i',
      ], reason: "root is reached by the card's login and sudo, never by root's own login");
    });

    // Harm: a shell that keeps a stale size garbles full-screen programs, an editor or top, on the machine.
    testWidgets('the console fills its page and tells the shell each new size of the window', (tester) async {
      await World.startBackend(World.work);
      final machine = await _withTheCard(tester);
      await openConsole(tester, machine);
      await _tap(tester, 'ssh-console-open');
      expect(find.byType(AlertDialog), findsNothing, reason: 'the console stands in its page, not in a dialog');
      final terminal = World.terminals.last;
      expect(terminal.sizes, isNotEmpty, reason: 'the shell is told the size it opens at');
      int columns(String size) => int.parse(size.split('x').first);
      final before = columns(terminal.sizes.last);
      tester.view.physicalSize = const Size(1900, 1100);
      addTearDown(tester.view.resetPhysicalSize);
      await World.settle(tester);
      expect(columns(terminal.sizes.last), greaterThan(before), reason: 'a wider window gives the shell more columns');
    });

    // Harm: an ssh left running after its console is closed or its page left holds the machine with nobody at it.
    testWidgets('closing the console, or leaving its page, ends its shell', (tester) async {
      await World.startBackend(World.work);
      final machine = await _withTheCard(tester);
      await openConsole(tester, machine);
      await _tap(tester, 'ssh-console-open');
      final first = World.terminals.last;
      await _tap(tester, 'ssh-console-close');
      await _tap(tester, 'ssh-console-close-yes');
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await World.settle(tester);
      expect(first.closed, isTrue, reason: 'Close the console ends the shell');
      expect(find.byKey(const Key('ssh-console-open')), findsOneWidget, reason: 'the page offers it again');
      await _tap(tester, 'ssh-console-open');
      final second = World.terminals.last;
      World.shell.choosePlace(ShellPlace(Section.machine, machine: machine, machineSection: MachineSection.projects));
      await World.settle(tester);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      expect(second.closed, isTrue, reason: 'leaving the page ends the shell');
    });

    testWidgets('root chosen on one machine is not chosen on the next console opened', (tester) async {
      await World.startBackend(World.work);
      final machine = await _withTheCard(tester);
      final spare = Machine.fromHostCard(
        host.HostCardSsh(
          name: 'spare',
          address: '203.0.113.8',
          sshPort: 22,
          hostKey: buildHost.hostKey!,
          login: 'hana',
          publicKey: buildHost.hostKey!,
        ),
        socketPath: '/unused-spare',
      );
      await World.machines.add(spare);
      await openConsole(tester, machine);
      await tester.tap(find.descendant(of: find.byKey(const Key('ssh-console-login')), matching: find.text('root')));
      await World.settle(tester);
      await openConsole(tester, spare);
      await openConsole(tester, machine);
      final login = tester.widget<SegmentedButton<bool>>(find.byKey(const Key('ssh-console-login')));
      expect(login.selected, {false}, reason: 'root is chosen anew on each console, never carried over');
    });

    testWidgets('an Organization Admin not listed as the machine\'s admin sees no switch', (tester) async {
      await World.startBackend(World.work);
      final machine = await _withTheCard(tester, me: 'olive');
      await openConsole(tester, machine);
      expect(find.byKey(const Key('ssh-console-open')), findsOneWidget, reason: 'the own console stands');
      expect(find.byKey(const Key('ssh-console-login')), findsNothing, reason: 'root takes no key of olive');
    });
  });

  // Harm: a repository with commits not yet at central reads as at central, and its work is trusted as kept there.
  testWidgets('a project opened from its machine says of each repository whether it is at central', (tester) async {
    final tasks = [
      ...World.work,
      Task.from(const {
        'name': 'porelo-demo-docs',
        'task': 'docs',
        'project': 'demo',
        'repository': 'demo-docs',
        'running': true,
        'state': 'Up 2 minutes',
      }),
    ];
    await World.startBackend(tasks);
    World.backend.theProjectsItHas = [
      ...World.backend.theProjectsItHas,
      Project.from(const {
        'name': 'demo',
        'carried': true,
        'repositories': [
          {'name': 'demo'},
          {'name': 'demo-docs'},
        ],
      }),
    ];
    final connections = FixtureConnections(['build'])
      ..hostProgress = HostProgress.read('''
{"projects":[{"project":"demo","state":"carried","repositories":[
{"repository":"demo","state":"taken","central":{"state":"ahead","commits":2}},
{"repository":"demo-docs","state":"taken","central":{"state":"up-to-date"}}
]}]}
''');
    final machine = await _withTheCard(tester, connections: connections);
    World.shell.choosePlace(ShellPlace(Section.machine, machine: machine, machineSection: MachineSection.projects));
    await World.settle(tester);
    await _tap(tester, 'project build/demo');
    for (final (repository, words) in [
      ('demo', ['carried', '2 commits ahead of central', 'no task running']),
      ('demo-docs', ['carried', 'at central', '1 task running: docs']),
    ]) {
      final row = find.byKey(Key('repository-$repository'));
      expect(row, findsOneWidget, reason: repository);
      for (final each in words) {
        expect(
          find.descendant(of: row, matching: find.textContaining(each)),
          findsOneWidget,
          reason: '$repository $each',
        );
      }
    }
  });

  // Harm: a repository the machine says it does not carry reads as carried, and work is started there to be refused.
  testWidgets('a repository its machine says it does not carry is not shown as carried', (tester) async {
    await World.startBackend(World.work);
    World.backend.theProjectsItHas = [
      ...World.backend.theProjectsItHas,
      Project.from(const {
        'name': 'demo',
        'carried': true,
        'repositories': [
          {'name': 'demo', 'own': true},
          {'name': 'demo-api', 'carriedHere': true, 'central': 'up-to-date'},
          {'name': 'demo-docs', 'carriedHere': false},
        ],
      }),
    ];
    final connections = FixtureConnections(['build'])
      ..hostProgress = HostProgress.read('''
{"projects":[{"project":"demo","state":"carried","repositories":[
{"repository":"demo-api","state":"taken","central":{"state":"up-to-date"}},
{"repository":"demo-docs","state":"taken","central":{"state":"up-to-date"}}
]}]}
''');
    final machine = await _withTheCard(tester, connections: connections);
    World.shell.choosePlace(ShellPlace(Section.machine, machine: machine, machineSection: MachineSection.projects));
    await World.settle(tester);
    await _tap(tester, 'project build/demo');
    await World.showRepository(tester, 'demo-docs');
    final row = find.byKey(const Key('repository-demo-docs'));
    expect(find.descendant(of: row, matching: find.textContaining('not carried here')), findsOneWidget);
    expect(find.descendant(of: row, matching: find.textContaining('at central')), findsNothing);
    expect(tester.widget<ListTile>(row).onTap, isNull, reason: 'a tap on it starts work there');
  });

  // Harm: a repository the host says is not carried there, which the daemon does not list, is started from its row.
  testWidgets('a repository the host says the machine does not carry yet is not started from its row', (tester) async {
    await World.startBackend(World.work);
    World.backend.theProjectsItHas = [
      ...World.backend.theProjectsItHas,
      Project.from(const {
        'name': 'demo',
        'file': '/srv/demo/project.yml',
        'repositories': [
          {'name': 'demo', 'own': true},
          {'name': 'demo-api', 'carriedHere': true, 'central': 'up-to-date'},
        ],
      }),
    ];
    final connections = FixtureConnections(['build'])
      ..hostProgress = HostProgress.read('''
{"projects":[{"project":"demo","state":"carried","repositories":[
{"repository":"demo-api","state":"taken","central":{"state":"up-to-date"}},
{"repository":"demo-docs","state":"waiting"}
]}]}
''');
    final machine = await _withTheCard(tester, connections: connections);
    World.shell.choosePlace(ShellPlace(Section.machine, machine: machine, machineSection: MachineSection.projects));
    await World.settle(tester);
    await _tap(tester, 'project build/demo');
    final row = find.byKey(const Key('repository-demo-docs'));
    expect(find.descendant(of: row, matching: find.textContaining('not carried')), findsOneWidget);
    expect(tester.widget<ListTile>(row).onTap, isNull, reason: 'a tap on it starts work there');
    expect(
      tester.widget<ListTile>(find.byKey(const Key('repository-demo-api'))).onTap,
      isNotNull,
      reason: 'one carried starts',
    );
  });

  // Harm: what a person cannot read of the machine reads as nothing carried and nothing running.
  testWidgets("a project on a machine one is no Machine Admin of says what is not read", (tester) async {
    await World.startBackend(World.work);
    World.backend.theProjectsItHas = [
      ...World.backend.theProjectsItHas,
      Project.from(const {
        'name': 'demo',
        'carried': true,
        'repositories': [
          {'name': 'demo'},
        ],
      }),
    ];
    final machine = await _withTheCard(tester, me: 'mia');
    World.shell.choosePlace(ShellPlace(Section.machine, machine: machine, machineSection: MachineSection.projects));
    await World.settle(tester);
    await _tap(tester, 'project build/demo');
    final row = find.byKey(const Key('repository-demo'));
    expect(find.descendant(of: row, matching: find.textContaining('carried: not read')), findsOneWidget);
    expect(find.descendant(of: row, matching: find.textContaining('central: not read')), findsOneWidget);
  });

  Future<Machine> demoFromTheMachine(WidgetTester tester) async {
    await World.startBackend(World.work);
    World.backend.theProjectsItHas = [
      ...World.backend.theProjectsItHas,
      Project.from(const {
        'name': 'demo',
        'carried': true,
        'repositories': [
          {'name': 'demo'},
        ],
      }),
    ];
    final machine = await _withTheCard(tester);
    World.shell.choosePlace(ShellPlace(Section.machine, machine: machine, machineSection: MachineSection.projects));
    await World.settle(tester);
    await _tap(tester, 'project build/demo');
    return machine;
  }

  // Harm: a machine that stopped answering shows its last list of work as what runs now.
  testWidgets('a project on a machine that does not answer says its tasks are not read, and the state', (tester) async {
    await demoFromTheMachine(tester);
    World.backend.absent = const VarlinkDisconnected('gone');
    World.backend.lose();
    await World.settle(tester);
    await World.showRepository(tester, 'demo');
    final row = find.byKey(const Key('repository-demo'));
    expect(find.descendant(of: row, matching: find.textContaining('tasks: not read')), findsOneWidget);
    final head = find.byType(PageHead).first;
    expect(
      find.descendant(of: head, matching: find.byType(StateChip)),
      findsOneWidget,
      reason: "the machine's state",
    );
    expect(
      tester.widget<StateChip>(find.descendant(of: head, matching: find.byType(StateChip))).words,
      'Not connected',
    );
  });

  // Harm: a project shown from the finder keeps the machine it was last opened from, and that machine's states read as
  // the project's.
  testWidgets('a project shown by the finder forgets the machine it was last opened from', (tester) async {
    await demoFromTheMachine(tester);
    World.shell.show('work.start', section: Section.project);
    await World.settle(tester);
    final path = tester.widget<PageHead>(find.byType(PageHead).first).path.map((step) => step.label).toList();
    expect(path, ['My projects']);
    expect(find.byKey(const Key('project-general-page')), findsNothing);
  });

  // Harm: a project its machine waits for the token for reads as carried, on its row and on its page however that is
  // opened, and work is started there that the machine refuses.
  testWidgets('a project its machine waits for the token for is never carried, and no work starts in it', (
    tester,
  ) async {
    await World.startBackend(World.work);
    World.backend.theProjectsItHas = [
      ...World.backend.theProjectsItHas,
      Project.from(const {
        'name': 'demo',
        'file': '/srv/demo/project.yml',
        'carried': true,
        'repositories': [
          {'name': 'demo', 'own': true},
          {'name': 'demo-api', 'carriedHere': true, 'central': 'up-to-date'},
        ],
      }),
    ];
    // What `org status` answers for a project put on the machine before its admin gave the token.
    final connections = FixtureConnections(['build'])
      ..hostProgress = HostProgress.read(
        '{"projects":[{"project":"demo","state":"waiting-for-token","why":"no key to read the central forge"}]}',
      );
    final machine = await _withTheCard(tester, connections: connections);
    World.shell.choosePlace(ShellPlace(Section.machine, machine: machine, machineSection: MachineSection.projects));
    await World.settle(tester);
    final listRow = find.byKey(const ValueKey('projects-row build/demo'));
    expect(find.descendant(of: listRow, matching: find.textContaining('arried')), findsNothing);
    expect(find.descendant(of: listRow, matching: find.textContaining('waits for your')), findsOneWidget);

    Future<void> neverCarried(String route) async {
      final facts = tester.widget<Text>(find.byKey(const Key('project-facts'))).data!;
      expect(facts, isNot(contains('carried')), reason: route);
      expect(facts, contains('waits for your'), reason: route);
      await World.showRepository(tester, 'demo-api');
      final row = find.byKey(const Key('repository-demo-api'));
      expect(
        find.descendant(of: row, matching: find.textContaining('carried')),
        findsNothing,
        reason: route,
      );
      expect(tester.widget<ListTile>(row).onTap, isNull, reason: '$route: a tap on it starts work there');
      final commands = tester.widget<ProjectDetailsPage>(find.byType(ProjectDetailsPage)).commands;
      for (final id in ['work.start', 'project.startAgents']) {
        expect(commands.where((each) => each.id == id).single.available, isFalse, reason: '$route: $id');
      }
      expect(find.byKey(const Key('project-give-token')), findsOneWidget, reason: route);
    }

    await _tap(tester, 'project build/demo');
    await neverCarried('opened from its machine');
    World.shell.show('work.start', section: Section.project);
    await World.settle(tester);
    await neverCarried('opened by the finder');
  });

  // Harm: right after the token was handed on, the machine still answers that it waits while it takes the project's
  // repositories, and the machine's own list of projects asks for the token again as if it had not arrived.
  testWidgets("a project whose token was handed on is said as taken on the machine's list, with no token offered", (
    tester,
  ) async {
    final connections = FixtureConnections(['build']);
    final machine = await _waitingDemo(tester, connections: connections);
    await connections.progress('build');
    World.shell.choosePlace(ShellPlace(Section.machine, machine: machine, machineSection: MachineSection.projects));
    await World.settle(tester);
    final listRow = find.byKey(const ValueKey('projects-row build/demo'));
    List<String> tokens() => [
      for (final menu in tester.widgetList<CommandMenu>(
        find.descendant(of: listRow, matching: find.byType(CommandMenu)),
      ))
        for (final command in menu.commands)
          if (command.id.startsWith('giveToken/')) command.id,
    ];
    expect(find.descendant(of: listRow, matching: find.textContaining('waits for your')), findsOneWidget);
    expect(tokens(), ['giveToken/build/demo']);

    // As the token's step does once the machine took the token; it still says it waits.
    await connections.tokenTaken('build');
    await World.settle(tester);
    expect(find.descendant(of: listRow, matching: find.textContaining('waits for your')), findsNothing);
    expect(find.descendant(of: listRow, matching: find.textContaining('is taking it')), findsOneWidget);
    expect(tokens(), isEmpty);
  });

  // Harm: the project's own page says each repository waits for the token just given, beside a head that says it is
  // being taken, and refuses work in words that ask for the token again.
  testWidgets("a project whose token was handed on says so in its repositories' rows too", (tester) async {
    await World.startBackend(World.work);
    World.backend.theProjectsItHas = [
      ...World.backend.theProjectsItHas,
      Project.from(const {
        'name': 'demo',
        'file': '/srv/demo/project.yml',
        'carried': true,
        'repositories': [
          {'name': 'demo', 'own': true},
          {'name': 'demo-api', 'carriedHere': true, 'central': 'up-to-date'},
        ],
      }),
    ];
    final connections = FixtureConnections(['build'])
      ..hostProgress = HostProgress.read('{"projects":[{"project":"demo","state":"waiting-for-token"}]}');
    final machine = await _withTheCard(tester, connections: connections);
    await connections.progress('build');
    await connections.tokenTaken('build');
    World.shell.choosePlace(ShellPlace(Section.machine, machine: machine, machineSection: MachineSection.projects));
    await World.settle(tester);
    await _tap(tester, 'project build/demo');
    await World.showRepository(tester, 'demo-api');
    final row = find.byKey(const Key('repository-demo-api'));
    expect(find.descendant(of: row, matching: find.textContaining('waits for your')), findsNothing);
    expect(find.descendant(of: row, matching: find.textContaining('is taking it')), findsOneWidget);
    expect(tester.widget<ListTile>(row).onTap, isNull, reason: 'nothing of it taken yet');
    final start = tester
        .widget<ProjectDetailsPage>(find.byType(ProjectDetailsPage))
        .commands
        .singleWhere((each) => each.id == 'work.start');
    expect(start.available, isFalse);
  });

  // Harm: while the machine waits for the token for one new repository, the ones it has taken refuse work (seen live).
  testWidgets('a waiting project starts work in the repositories its machine has taken, not in the one that waits', (
    tester,
  ) async {
    await World.startBackend(World.work);
    World.backend.theProjectsItHas = [
      ...World.backend.theProjectsItHas,
      Project.from(const {
        'name': 'demo',
        'file': '/srv/demo/project.yml',
        'carried': true,
        'repositories': [
          {'name': 'demo', 'own': true},
          {'name': 'demo-api', 'carriedHere': true, 'central': 'up-to-date'},
          {'name': 'demo-docs'},
        ],
      }),
    ];
    final connections = FixtureConnections(['build'])
      ..hostProgress = HostProgress.read(
        '{"projects":[{"project":"demo","state":"waiting-for-token","why":"demo-docs: waits for a central token",'
        '"repositories":[{"repository":"demo-api","state":"taken","central":{"state":"up-to-date"}},'
        '{"repository":"demo-docs","state":"waiting","why":"waits for a central token"}]}]}',
      );
    final machine = await _withTheCard(tester, connections: connections);
    World.shell.choosePlace(ShellPlace(Section.machine, machine: machine, machineSection: MachineSection.projects));
    await World.settle(tester);
    await _tap(tester, 'project build/demo');
    await World.showRepository(tester, 'demo-api');
    final taken = find.byKey(const Key('repository-demo-api'));
    expect(find.descendant(of: taken, matching: find.textContaining('token')), findsNothing);
    expect(
      tester.widget<ListTile>(taken).onTap,
      isNotNull,
      reason: 'work starts in a repository the machine has taken',
    );
    final commands = tester.widget<ProjectDetailsPage>(find.byType(ProjectDetailsPage)).commands;
    expect(commands.where((each) => each.id == 'work.start').single.available, isTrue);
    await World.showRepository(tester, 'demo-docs');
    final waiting = find.byKey(const Key('repository-demo-docs'));
    expect(find.descendant(of: waiting, matching: find.textContaining('waits for your')), findsOneWidget);
    expect(tester.widget<ListTile>(waiting).onTap, isNull, reason: 'no work starts in the repository that waits');
    expect(find.byKey(const Key('project-give-token')), findsOneWidget);
    // The token is offered on the row that waits for it, not on the one taken.
    List<String> menu(String repository) => [
      for (final each in tester.widget<CommandMenu>(find.byKey(Key('repository-menu $repository'))).commands)
        each.label,
    ];
    expect(menu('demo-api').where((label) => label.contains('token')), isEmpty);
    expect(menu('demo-docs').where((label) => label.contains('token')), isNotEmpty);
  });

  // Harm: a project of a machine no organization's card names, opened from that machine's page while an organization is
  // read, crashes the window.
  testWidgets('a project of this machine opens from its page while an organization is read', (tester) async {
    await World.startBackend(World.work);
    World.backend.theProjectsItHas = [
      ...World.backend.theProjectsItHas,
      Project.from(const {
        'name': 'demo',
        'file': '/srv/demo/project.yml',
        'repositories': [
          {'name': 'demo'},
        ],
      }),
    ];
    await World.startApp(
      tester,
      organizationSource: FixtureOrganization(organizationFor('hana')),
      hostConnections: FixtureConnections(['build']),
    );
    final machine = World.machines.current;
    expect(machine.hostCard, isNull);
    World.shell.choosePlace(ShellPlace(Section.machine, machine: machine, machineSection: MachineSection.projects));
    await World.settle(tester);
    await _tap(tester, 'project ${machine.name}/demo');
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('repository-demo')), findsOneWidget);
  });

  // Harm: work starts in a project its machine waits for the token for, from *Start work* on the machine's page,
  // which takes the only project the machine lists.
  testWidgets('start work on a machine waiting for the token takes no project there', (tester) async {
    final machine = await _waitingDemo(tester);
    World.shell.choosePlace(ShellPlace(Section.machine, machine: machine));
    await World.settle(tester);
    // Asked of a machine listing other projects too, it is not offered among them.
    await World.tapInView(tester, 'organization.startWork/build');
    await World.settle(tester);
    expect(find.byKey(const ValueKey('new-work-in demo')), findsNothing);
    await tester.tapAt(Offset.zero);
    await World.settle(tester);
    // Asked of a machine listing it alone, it is not taken for the one project there.
    World.backend.theProjectsItHas = [
      for (final each in World.backend.theProjectsItHas)
        if (each.name == 'demo') each,
    ];
    await World.tapInView(tester, 'organization.startWork/build');
    await World.settle(tester);
    expect(World.backend.taken, isEmpty);
    expect(World.starting.project?.name, isNot('demo'));
  });

  // Harm: a saved job starts in a project its machine waits for the token for.
  testWidgets('a saved job does not start in a project its machine waits for the token for', (tester) async {
    final machine = await _waitingDemo(tester);
    await World.templates.keep(
      const Template(name: 'nightly', project: 'demo', agent: 'an-agent', mode: Mode.agent, prompt: 'run'),
    );
    World.shell.choosePlace(ShellPlace(Section.machine, machine: machine, machineSection: MachineSection.projects));
    await World.settle(tester);
    await _tap(tester, 'project build/demo');
    // Below the page's explanation, which stands open the first time.
    final row = tester.widget<TemplateRow>(find.byType(TemplateRow, skipOffstage: false));
    expect(row.unavailable, isNotNull);
    row.onPressed();
    await World.settle(tester);
    expect(World.backend.taken, isEmpty);
    expect(World.starting.project, isNull);
  });

  // Harm: opening the start form asks the machine as root for a person who is no Machine Admin of it, a refused login
  // that counts against them.
  testWidgets('starting work as a member asks the machine nothing as root', (tester) async {
    await World.startBackend(World.work);
    World.backend.theProjectsItHas = [
      ...World.backend.theProjectsItHas,
      Project.from(const {
        'name': 'demo',
        'file': '/srv/demo/project.yml',
        'repositories': [
          {'name': 'demo'},
        ],
      }),
    ];
    final connections = FixtureConnections(['build']);
    final machine = await _withTheCard(tester, me: 'mia', connections: connections);
    World.shell.choosePlace(ShellPlace(Section.machine, machine: machine, machineSection: MachineSection.projects));
    await World.settle(tester);
    await _tap(tester, 'project build/demo');
    await World.showRepository(tester, 'demo');
    await tester.tap(find.byKey(const Key('repository-demo')));
    await World.settle(tester);
    expect(World.starting.project?.name, 'demo', reason: 'the start form opened');
    expect(connections.asked.where((each) => each.startsWith('progress') || each.startsWith('refresh')), isEmpty);
  });

  // Harm: each page that shows the machine asks it again as root, a fan of logins its host counts, where one answer
  // per connection is what there is to read.
  testWidgets('the machine is asked how far it has come once, whichever of its pages open', (tester) async {
    final connections = FixtureConnections(['build']);
    final machine = await _waitingDemo(tester, connections: connections);
    int asks() => connections.asked.where((each) => each == 'progress build').length;
    expect(asks(), 1, reason: 'asked once as the connection was read');
    for (var round = 0; round < 2; round++) {
      World.shell.choosePlace(ShellPlace(Section.machine, machine: machine));
      await World.settle(tester);
      World.shell.choosePlace(ShellPlace(Section.machine, machine: machine, machineSection: MachineSection.projects));
      await World.settle(tester);
      await _tap(tester, 'project build/demo');
    }
    expect(asks(), 1);
  });

  // Harm: Refresh leaves a project's page saying it waits for the token after the machine took it, and its work
  // refused, where Refresh is the way to read the machine again.
  testWidgets("Refresh asks the machine again on a project's page", (tester) async {
    final connections = FixtureConnections(['build']);
    final machine = await _waitingDemo(tester, connections: connections);
    await World.settings.setRefreshSeconds(0);
    World.shell.choosePlace(ShellPlace(Section.machine, machine: machine, machineSection: MachineSection.projects));
    await World.settle(tester);
    await _tap(tester, 'project build/demo');
    expect(tester.widget<Text>(find.byKey(const Key('project-facts'))).data, contains('waits for your'));
    connections.hostProgress = HostProgress.read(
      '{"projects":[{"project":"demo","state":"carried","repositories":[{"repository":"demo","state":"taken"}]}]}',
    );
    await World.tapInView(tester, 'refresh-all');
    await World.settle(tester);
    expect(tester.widget<Text>(find.byKey(const Key('project-facts'))).data, isNot(contains('waits for your')));
  });

  /// Machine `build`, whose Porelo lists `demo` in [hostState] and whose host was asked once, as root, while it waited
  /// for the token; its project page open, from the machine, and nothing asked again on a timer.
  Future<FixtureConnections> waitedOnce(WidgetTester tester, {String? login}) async {
    await World.startBackend(World.work);
    World.backend.theProjectsItHas = [...World.backend.theProjectsItHas, _demoListed('waiting-for-token')];
    final connections = FixtureConnections(['build'])
      ..hostProgress = HostProgress.read('{"projects":[{"project":"demo","state":"waiting-for-token"}]}');
    final machine = await _withTheCard(tester, connections: connections, login: login);
    await World.settings.setRefreshSeconds(0);
    World.shell.choosePlace(ShellPlace(Section.machine, machine: machine, machineSection: MachineSection.projects));
    await World.settle(tester);
    await _tap(tester, 'project build/demo');
    expect(tester.widget<Text>(find.byKey(const Key('project-facts'))).data, contains('waits for your'));
    expect(find.byKey(const Key('project-give-token')), findsOneWidget);
    return connections;
  }

  /// What Porelo answers now that the host carries `demo`: it reads the host afresh on every call.
  void carriedNow() => World.backend.theProjectsItHas = [
    for (final each in World.backend.theProjectsItHas)
      if (each.name == 'demo') _demoListed('carried') else each,
  ];

  void carriedAndNoLongerWaiting(WidgetTester tester) {
    expect(tester.widget<Text>(find.byKey(const Key('project-facts'))).data, isNot(contains('waits for your')));
    expect(find.byKey(const Key('project-give-token')), findsNothing);
    final row = find.byKey(const Key('repository-demo'));
    expect(find.descendant(of: row, matching: find.textContaining('carried')), findsOneWidget);
    expect(find.descendant(of: row, matching: find.textContaining('token')), findsNothing);
    final commands = tester.widget<ProjectDetailsPage>(find.byType(ProjectDetailsPage)).commands;
    expect(commands.where((each) => each.id == 'work.start').single.available, isTrue);
  }

  // Harm: once the machine took the token, its project's page still says it waits for it, offers the token again and
  // refuses work there until the window is restarted (seen live).
  testWidgets("a project its machine's Porelo answers carried after a token wait no longer waits, with no restart", (
    tester,
  ) async {
    final connections = await waitedOnce(tester);
    carriedNow();
    // Work moving elsewhere has the window read the projects again, as it does on every push of the work.
    World.backend.publish(World.backend.tasksNow);
    await World.settle(tester);
    carriedAndNoLongerWaiting(tester);
    expect(connections.asked.where((each) => each == 'progress build'), hasLength(1), reason: 'no root login more');
  });

  // Harm: once the machine's watch of its work ended, nothing it says reaches the window any more, and a project
  // carried since reads as waiting for the token until a restart.
  testWidgets('a project carried after its machine ended the watch no longer waits, once the watch is open again', (
    tester,
  ) async {
    await waitedOnce(tester);
    final opened = World.backend.watchesOpened;
    World.backend.endWatch();
    await World.settle(tester);
    carriedNow();
    await tester.pump(const Duration(seconds: 2));
    await World.settle(tester);
    expect(World.backend.watchesOpened, greaterThan(opened), reason: 'the watch was opened again');
    carriedAndNoLongerWaiting(tester);
  });

  // Harm: a machine whose watch sends nothing when it is opened again leaves a token wait it ended meanwhile on the page
  // until the next change of its work, or the quiet refresh a minute later.
  testWidgets('a watch opened again reads the projects anew, though the machine pushes nothing on opening', (
    tester,
  ) async {
    await waitedOnce(tester);
    World.backend.pushesOnOpen = false;
    final opened = World.backend.watchesOpened;
    World.backend.endWatch();
    await World.settle(tester);
    carriedNow();
    await tester.pump(const Duration(seconds: 2));
    await World.settle(tester);
    expect(World.backend.watchesOpened, greaterThan(opened), reason: 'the watch was opened again');
    carriedAndNoLongerWaiting(tester);
  });

  /// Machine `build`, whose Porelo lists `demo` waiting for the token and whose host was asked once, as root, while it
  /// waited; pat administers both the machine and the project, and nothing is asked again on a timer.
  Future<FixtureConnections> patWaitedOnce(WidgetTester tester, {FixtureConnections? connecting}) async {
    await World.startBackend(World.work);
    World.backend.theProjectsItHas = [...World.backend.theProjectsItHas, _demoListed('waiting-for-token')];
    final connections = (connecting ?? FixtureConnections(['build']))
      ..hostProgress = HostProgress.read('{"projects":[{"project":"demo","state":"waiting-for-token"}]}');
    await _withTheCard(
      tester,
      me: 'pat',
      connections: connections,
      organizationHost: OrganizationHost(
        name: buildHost.name,
        address: buildHost.address,
        port: buildHost.port,
        hostKey: buildHost.hostKey,
        webPort: buildHost.webPort,
        admins: const ['pat'],
        projects: const ['demo'],
      ),
    );
    await World.settings.setRefreshSeconds(0);
    // Read after the host was asked, as the work's pushes read it.
    World.backend.publish(World.backend.tasksNow);
    await World.settle(tester);
    return connections;
  }

  // Harm: once the machine took the token, the organization's list of a person's projects still says it waits for it
  // and offers the token again, until the window is restarted.
  testWidgets("a project its machine's Porelo answers carried no longer waits in the organization's projects", (
    tester,
  ) async {
    final connections = await patWaitedOnce(tester);
    World.shell.choosePlace(const ShellPlace(Section.projects));
    await World.settle(tester);
    final row = find.byKey(const ValueKey('my-project demo'));
    expect(find.descendant(of: row, matching: find.textContaining('waits for your')), findsOneWidget);
    carriedNow();
    World.backend.publish(World.backend.tasksNow);
    await World.settle(tester);
    expect(find.descendant(of: row, matching: find.textContaining('waits for your')), findsNothing);
    expect(connections.asked.where((each) => each == 'progress build'), hasLength(1), reason: 'no root login more');
  });

  bool projectRowWaits(WidgetTester tester) => find
      .descendant(of: find.byKey(const ValueKey('my-project demo')), matching: find.textContaining('waits for your'))
      .evaluate()
      .isNotEmpty;

  // Harm: a card whose address no longer is the organization's machine lends its list to that machine's word.
  testWidgets("a card that is not the organization's machine any more reads nothing into its word", (tester) async {
    await patWaitedOnce(tester, connecting: _MovedConnections(['build']));
    World.shell.choosePlace(const ShellPlace(Section.projects));
    carriedNow();
    World.backend.publish(World.backend.tasksNow);
    await World.settle(tester);
    expect(projectRowWaits(tester), isTrue);
  });

  // Harm: the page of a machine whose card names the host under another login of this person goes on saying it waits
  // for the token after its own Porelo answered the project carried.
  testWidgets("a machine's own page under another login takes its own Porelo's word on the token", (tester) async {
    await waitedOnce(tester, login: 'hana-builds');
    carriedNow();
    World.backend.publish(World.backend.tasksNow);
    await World.settle(tester);
    carriedAndNoLongerWaiting(tester);
  });

  // Harm: once the machine took the token, the organization's row of the machine still says it waits for it, and
  // calls the project not ready to work on, until the window is restarted.
  testWidgets("a project its machine's Porelo answers carried no longer waits on the organization's machine row", (
    tester,
  ) async {
    await patWaitedOnce(tester);
    World.shell.choosePlace(
      const ShellPlace(Section.organization, organization: 'acme', organizationSection: OrganizationSection.machines),
    );
    await World.settle(tester);
    final row = find.byKey(const ValueKey('organization-machine build'));
    expect(find.descendant(of: row, matching: find.textContaining('waits for your')), findsWidgets);
    carriedNow();
    World.backend.publish(World.backend.tasksNow);
    await World.settle(tester);
    expect(find.descendant(of: row, matching: find.textContaining('waits for your')), findsNothing);
  });

  // Harm: each start form a Machine Admin opens logs in to the machine as root again, for what it said already.
  testWidgets('opening the start form takes what the machine said, asking nothing more', (tester) async {
    await World.startBackend(World.work);
    World.backend.theProjectsItHas = [
      ...World.backend.theProjectsItHas,
      Project.from(const {
        'name': 'demo',
        'file': '/srv/demo/project.yml',
        'repositories': [
          {'name': 'demo'},
        ],
      }),
    ];
    final connections = FixtureConnections(['build'])
      ..hostProgress = HostProgress.read(
        '{"projects":[{"project":"demo","state":"carried","repositories":[{"repository":"demo","state":"taken"}]}]}',
      );
    final machine = await _withTheCard(tester, connections: connections);
    World.shell.choosePlace(ShellPlace(Section.machine, machine: machine, machineSection: MachineSection.projects));
    await World.settle(tester);
    await _tap(tester, 'project build/demo');
    await World.showRepository(tester, 'demo');
    await tester.tap(find.byKey(const Key('repository-demo')));
    await World.settle(tester);
    expect(World.starting.project?.name, 'demo', reason: 'the start form opened');
    expect(connections.asked.where((each) => each == 'progress build'), hasLength(1));
  });
}

/// Connections to machine `build` whose organization now names it at another address than its cards hold.
class _MovedConnections extends FixtureConnections {
  _MovedConnections(super.hosts);

  @override
  Object? machineOf(String host) => (address: '192.0.2.200', port: buildHost.port, hostKey: buildHost.hostKey);
}
