import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/app/templates.dart';
import 'package:porelo_frontend/src/ui/command_menu.dart';
import 'package:porelo_frontend/src/ui/start_work_view.dart';

import '../features/step/the_project_has_the_repositories.dart';
import '../features/support/world.dart';
import '../support/menu_entries.dart';

Future<void> _project(WidgetTester tester) async {
  await World.startBackend(World.work);
  await World.startApp(tester);
  await theProjectHasTheRepositories(tester, 'checkout', 'checkout, payments-api, billing-api');
  World.fleet.selectProject('checkout');
  World.shell.goTo(Section.project);
  await World.settle(tester);
}

Future<void> _start(WidgetTester tester) async {
  World.starting.chooseAgent('an-agent');
  await World.settle(tester);
  await World.pressStart(tester);
}

void main() {
  // Harm: a changed current machine must not redirect a repository action from the displayed page.
  testWidgets('repository commands reselect the displayed project in the full shell', (tester) async {
    await _project(tester);
    final first = World.machines.current;
    const second = Machine(name: 'elsewhere', socketPath: '/unused');
    World.elsewhere.theProjectsItHas = List.of(World.backend.theProjectsItHas);
    await World.machines.add(second);
    World.shell.goTo(Section.projects);
    await World.settle(tester);
    await World.tapInView(tester, 'project ${first.name}/checkout');
    World.machines.select(second);
    await World.settle(tester);
    await World.fromARepositorysMenu(tester, 'billing-api', 'start-in');
    expect(World.machines.current, first, reason: 'the repository operation must reselect its displayed machine');
    await _start(tester);
    expect(World.backend.starts.map((start) => start.repository), ['billing-api']);
    expect(World.elsewhere.starts, isEmpty);
  });

  // Harm: the page's own button starts work on the machine chosen last, or in another project than the page's.
  testWidgets('the button starts in the page\'s project on its machine, from the first step', (tester) async {
    await _project(tester);
    await theProjectHasTheRepositories(tester, 'checkout', 'checkout');
    final first = World.machines.current;
    const second = Machine(name: 'elsewhere', socketPath: '/unused');
    World.elsewhere.theProjectsItHas = List.of(World.backend.theProjectsItHas);
    await World.machines.add(second);
    World.shell.goTo(Section.projects);
    await World.settle(tester);
    await World.tapInView(tester, 'project ${first.name}/checkout');
    World.machines.select(second);
    await World.settle(tester);
    await World.tapInView(tester, 'project-start-work');
    expect(World.startStepShown(tester), 'Repositories', reason: 'also where the project has one repository alone');
    await _start(tester);
    expect(World.backend.starts.map((each) => (each.project, each.repository)), <(String, String)>[
      ('checkout', 'checkout'),
    ]);
    expect(World.elsewhere.starts, isEmpty);
  });

  // Harm: a person sees what work is started in only after going back, or a kept job asks what it already holds.
  testWidgets('a new start opens on the first step, a kept job on the task', (tester) async {
    await _project(tester);
    await theProjectHasTheRepositories(tester, 'checkout', 'checkout');
    await World.tapInView(tester, 'project-menu');
    await World.tapInView(tester, 'work.start');
    expect(World.startStepShown(tester), 'Repositories');
    expect(World.ofTheProjectChosen(tester, 'checkout'), isTrue, reason: 'the only one is chosen already');
    await World.leaveTheStart(tester);
    const job = Template(
      name: 'nightly',
      project: 'checkout',
      agent: 'an-agent',
      mode: Mode.unattended,
      prompt: 'Run the nightly tests',
      repository: 'checkout',
    );
    await World.templates.keep(job);
    World.shell.show('template.start/checkout/nightly', section: Section.project);
    await World.settle(tester);
    await World.tapInView(tester, 'highlighted');
    expect(World.startStepShown(tester), 'The task');
  });

  // Harm: the button starts what the menu refuses, or is grey without a word on why.
  testWidgets('the button is held with the menu\'s reason where no work can start', (tester) async {
    await _project(tester);
    World.backend.absent = const VarlinkDisconnected('gone');
    World.backend.lose();
    await World.settle(tester);
    final button = find.byKey(const Key('project-start-work'));
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    expect(tester.widget<Text>(find.byKey(const Key('project-start-why-not'))).data, 'This machine is not connected.');
    await tester.tap(button, warnIfMissed: false);
    await World.settle(tester);
    expect(find.byType(StartWorkDialog), findsNothing);
  });

  // Harm: work starts in a different repository than the row that opened the form.
  testWidgets('a row start keeps its repository until another is chosen', (tester) async {
    await _project(tester);
    await World.fromARepositorysMenu(tester, 'payments-api', 'start-in');
    expect(World.startStepShown(tester), 'Repositories', reason: 'every new start opens there');
    expect(World.ofTheProjectChosen(tester, 'payments-api'), isTrue);
    expect(World.ofTheProjectChosen(tester, 'billing-api'), isFalse);
    await _start(tester);
    expect(World.backend.starts.single.repository, 'payments-api');

    World.shell.goTo(Section.project);
    await World.settle(tester);
    await World.fromARepositorysMenu(tester, 'payments-api', 'start-in');
    await World.toStartStep(tester, StartPage.repository);
    await World.tapInView(tester, 'start-project-repository payments-api');
    await World.tapInView(tester, 'start-project-repository billing-api');
    await _start(tester);
    expect(World.backend.starts.map((each) => each.repository), <String>['payments-api', 'billing-api']);
  });

  // Harm: the visible row action starts different work than its menu action.
  testWidgets('the row button and menu start work in the same repository', (tester) async {
    await _project(tester);
    await World.tapInView(tester, 'repository-billing-api');
    await World.toStartStep(tester, StartPage.repository);
    expect(World.ofTheProjectChosen(tester, 'billing-api'), isTrue);
    await _start(tester);
    expect(World.backend.starts.single.repository, 'billing-api');

    World.shell.goTo(Section.project);
    await World.settle(tester);
    await World.fromARepositorysMenu(tester, 'billing-api', 'start-in');
    await _start(tester);
    expect(World.backend.starts.map((each) => each.repository), <String>['billing-api', 'billing-api']);
  });

  // Harm: a project-wide start silently inherits the last repository row's choice.
  testWidgets('the project start menu asks which repository to use', (tester) async {
    await _project(tester);
    await World.fromARepositorysMenu(tester, 'billing-api', 'start-in');
    await World.leaveTheStart(tester);
    await World.tapInView(tester, 'project-menu');
    await World.tapInView(tester, 'work.start');
    expect(World.ofTheProjectChosen(tester, 'billing-api'), isFalse);
    final next = find.byKey(const Key('wizard-next'));
    expect(tester.widget<ButtonStyleButton>(next).onPressed, isNull, reason: 'none is chosen yet');
    await World.tapInView(tester, 'start-project-repository payments-api');
    await _start(tester);
    expect(World.backend.starts.single.repository, 'payments-api');
  });

  // Harm: a row action launches work while its menu action refuses it.
  testWidgets('an unavailable row start has the menu reason and cannot start', (tester) async {
    await _project(tester);
    World.backend.theProjectsItHas = <Project>[
      for (final project in World.backend.theProjectsItHas)
        if (project.name == 'checkout')
          Project(
            name: project.name,
            securityClass: project.securityClass,
            file: '',
            mirror: project.mirror,
            pending: project.pending,
            tasks: project.tasks,
            running: project.running,
            prepared: project.prepared,
            preparedState: project.preparedState,
            repositories: project.repositories,
            repositoryStates: project.repositoryStates,
          )
        else
          project,
    ];
    await World.fleet.refresh(quietly: true);
    await World.settle(tester);
    final row = find.byKey(const Key('repository-payments-api'));
    expect(tester.widget<ListTile>(row).onTap, isNull);
    await World.tapInView(tester, 'repository-payments-api');
    expect(find.byType(StartWorkDialog), findsNothing);
    expect(World.backend.starts, isEmpty);
    await tester.tap(find.byKey(const Key('repository-menu payments-api')));
    await World.settle(tester);
    final item = tester.widget<MenuItemButton>(find.byKey(const Key('start-in-payments-api')));
    expect(item.enabled, isFalse);
    expect(find.textContaining('checkout is not on this machine'), findsOneWidget);
  });

  // Harm: a tile dispatches an action other than the command shown on it.
  testWidgets('a project menu runs its own command', (tester) async {
    await _project(tester);
    expect(World.notifications.mutedFor('checkout'), isFalse);
    await World.tapInView(tester, 'project-menu');
    await chooseMenuEntry(tester, find.byKey(const Key('notifications.mute')));
    await World.settle(tester);
    expect(World.notifications.mutedFor('checkout'), isTrue);
    expect(World.backend.starts, isEmpty);
  });

  // Harm: a tile runs an action when the command says it must not run.
  testWidgets('an unavailable menu action shows its reason and does not run', (tester) async {
    await _project(tester);
    final menu = tester.widget<CommandMenu>(find.byKey(const Key('project-menu')));
    final command = menu.commands.singleWhere((each) => each.id == 'project.default');
    expect(command.available, isFalse);
    await World.tapInView(tester, 'project-menu');
    final entry = await revealMenuEntry(tester, find.byKey(const Key('project.default')));
    expect(find.textContaining(command.unavailable!), findsOneWidget);
    await tester.tap(entry, warnIfMissed: false);
    await World.settle(tester);
    expect(find.byKey(const Key('default-dialog')), findsNothing);
    expect(World.backend.starts, isEmpty);
  });

  // Harm: a server put up from where its keys cannot be kept, refused only after the wizard was filled.

  // Harm: replacing tiles must not strand commands that open review or repository tools.
  testWidgets('the project menu preserves work review and repository tools once each', (tester) async {
    await _project(tester);
    final menu = tester.widget<CommandMenu>(find.byKey(const Key('project-menu')));
    final ids = menu.commands.map((command) => command.id).toList();
    expect(
      ids.toSet(),
      containsAll([
        'work.start',
        'project.startAgents',
        'gate.open',
        'project.messages',
        'egress.open',
        'project.prepare',
        'project.sync',
        'project.backups',
        'project.delete',
      ]),
    );
    expect(ids.length, ids.toSet().length, reason: 'each operation has one unambiguous menu destination');
  });
}
