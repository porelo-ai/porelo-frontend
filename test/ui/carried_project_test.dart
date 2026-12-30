import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/common.dart' as contract;
import 'package:porelo_contracts_wire/wire.dart' show BrokenAnswer;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/start_agents.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/app/start_work.dart';
import 'package:porelo_frontend/src/ui/start_agents_view.dart';

import '../features/support/world.dart';
import '../support/menu_entries.dart';
import '../support/said.dart';

Project _carried([String name = 'foo']) =>
    Project.from(said(contract.Project.fromJson, <String, dynamic>{'name': name, 'carried': true}));

Future<void> _onTheMachine(WidgetTester tester, Project project) async {
  await World.startBackend(World.work);
  World.backend.theProjectsItHas = <Project>[project];
  await World.startApp(tester);
  await World.fleet.refresh(quietly: true);
  World.fleet.selectProject(project.name);
  World.shell.goTo(Section.project);
  await World.settle(tester);
}

void main() {
  group('a project a machine carries and this person has not taken yet', () {
    test('it is carried where its machine says so, and a row that does not say is refused', () {
      final row = said(contract.Project.fromJson, <String, dynamic>{'name': 'foo'}).toJson()..remove('carried');
      expect(() => contract.Project.fromJson(row), throwsA(isA<BrokenAnswer>()));
      expect(_carried().carried, isTrue);
      expect(_carried().canBeActedOn, isFalse);
    });

    // Harm: the row says the project is not on the machine that carries it, and offers nothing.
    test('work and the agents can be asked for', () {
      expect(StartWork.whyNot(_carried()), isNull);
      expect(StartAgents.whyNot(_carried()), isNull);
      expect(
        StartWork.whyNot(Project.from(said(contract.Project.fromJson, <String, dynamic>{'name': 'gone'}))),
        isNotNull,
      );
    });

    // Harm: the list waits for a first start, and the first start waits for the list.
    testWidgets('Start work takes it, and the form opens on it', (tester) async {
      await _onTheMachine(tester, _carried());
      await World.tapInView(tester, 'project-menu');
      await World.tapInView(tester, 'work.start');
      expect(World.backend.taken, <String>['foo']);
      expect(World.starting.project?.name, 'foo');
    });

    // Harm: a person is told nothing when the machine refuses, and the press seems lost.
    testWidgets('a refused take says the machine\'s words, and opens no form', (tester) async {
      await _onTheMachine(tester, _carried());
      World.backend.takeAnswers = const TakenProject(reason: 'cannot-say', words: 'The forge did not answer.');
      await World.tapInView(tester, 'project-menu');
      await World.tapInView(tester, 'work.start');
      expect(find.textContaining('The forge did not answer.'), findsWidgets);
      expect(World.starting.project, isNull);
    });

    // Harm: a repository row's Start work on a carried project starts nothing and says nothing when the machine refuses
    // to take it, or asks the machine to take it twice; what reads the project's file is offered before it is there.
    testWidgets("a repository's Start work takes it once, and says a refused take", (tester) async {
      await _onTheMachine(
        tester,
        Project.from(
          said(contract.Project.fromJson, <String, dynamic>{
            'name': 'foo',
            'carried': true,
            'repositories': <Map<String, dynamic>>[
              <String, dynamic>{'name': 'api', 'own': false, 'carriedHere': true},
            ],
          }),
        ),
      );
      World.backend.takeAnswers = const TakenProject(reason: 'cannot-say', words: 'The forge did not answer.');
      await World.tapInView(tester, 'repository-menu api');
      for (final id in ['sync api', 'backups api', 'opens api', 'reach api']) {
        expect(tester.widget<MenuItemButton>(find.byKey(ValueKey<String>(id))).enabled, isFalse, reason: id);
      }
      await World.tapInView(tester, 'start-in api');
      expect(World.backend.taken, <String>['foo'], reason: 'taken once');
      expect(find.textContaining('The forge did not answer.'), findsWidgets);
      expect(World.starting.project, isNull, reason: 'nothing started');
    });

    // Harm: an older Porelo fails with a programmer's word.
    testWidgets('a Porelo with no take says it needs a newer one', (tester) async {
      await _onTheMachine(tester, _carried());
      World.backend.takesNoProject = true;
      await World.tapInView(tester, 'project-menu');
      await World.tapInView(tester, 'work.start');
      expect(find.textContaining('newer Porelo'), findsWidgets);
    });

    // Harm: the wizard opens empty for a project whose rows name no agent.
    testWidgets('the wizard takes it, then says what its rows lack', (tester) async {
      await _onTheMachine(tester, _carried());
      await World.tapInView(tester, 'project-menu');
      await World.tapInView(tester, 'project.startAgents');
      expect(World.backend.taken, <String>['foo']);
      expect(find.byType(StartAgentsWizard), findsNothing);
      expect(find.textContaining('which agent'), findsWidgets);
    });

    // Harm: *Delete* and the like are offered for a project with no file here to act on.
    testWidgets('what needs its file is not offered', (tester) async {
      await _onTheMachine(tester, _carried());
      await World.tapInView(tester, 'project-menu');
      for (final id in <String>['project.sync', 'project.backups', 'project.clear', 'project.delete']) {
        final found = await revealMenuEntry(tester, find.byKey(Key(id)));
        expect(found, findsOneWidget, reason: id);
        expect(tester.widget<MenuItemButton>(found).enabled, isFalse, reason: id);
      }
    });

    // Harm: the project's page says it is not here, on the machine that carries it.
    testWidgets('its page does not say it is not on this machine', (tester) async {
      await _onTheMachine(tester, _carried());
      World.shell.openProject(World.machines.current, 'foo');
      await World.settle(tester);
      expect(find.textContaining('not on this machine'), findsNothing);
      expect(find.textContaining('environment not prepared'), findsNothing);
    });
  });
}
