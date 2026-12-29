import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/common.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/fleet_backend.dart' show OperationFailed;
import 'package:porelo_frontend/src/app/machines.dart';
import 'package:porelo_frontend/src/app/shell_model.dart';
import 'package:porelo_frontend/src/app/start_work.dart' show StartWay;

import '../features/step/i_start_work_in_this_project.dart';
import '../features/support/world.dart';
import '../support/said.dart';

Project _project(String name, {String securityClass = 'guarded'}) => Project.from(
  said(contract.Project.fromJson, <String, dynamic>{
    'name': name,
    'securityClass': securityClass,
    'file': '/srv/$name/project.yml',
    'mirror': '/srv/$name/.porelo/mirror',
    'prepared': true,
    'preparedState': 'READY',
    'behindReason': 'MEASURED',
    'tasks': 0,
    'running': 0,
    'repositories': [
      {'name': 'app', 'upstream': 'https://example.org/acme/$name.git', 'tasks': 0, 'running': 0},
    ],
  }),
);

final _field = find.byKey(const Key('start-chat'));
final _arrow = find.byKey(const Key('start-chats'));

String _typed(WidgetTester tester) => tester.widget<TextField>(_field).controller!.text;

/// The chats offered under the field, in their order.
List<String> _offered(WidgetTester tester) => [
  for (final each in tester.widgetList<ListTile>(find.byType(ListTile)))
    if (each.key case ValueKey<String>(:final value) when value.startsWith('start-chat '))
      value.substring('start-chat '.length),
];

void main() {
  Future<void> open(WidgetTester tester, {String securityClass = 'guarded', List<Task> tasks = const []}) async {
    await World.startBackend(tasks);
    World.backend.theProjectsItHas = [_project('notes', securityClass: securityClass), _project('recipes')];
    await World.startApp(tester);
    World.machines.fleet.selectProject('notes');
    await iStartWorkInThisProject(tester);
  }

  Future<void> toMore(WidgetTester tester) async {
    await World.toStartStep(tester, StartPage.task);
    World.starting
      ..chooseAgent('other-agent')
      ..chooseMode(Mode.agent);
    await World.settle(tester);
    await tester.enterText(find.byKey(const Key('start-name')), 'price-api');
    await World.settle(tester);
    await World.openMoreOptions(tester);
  }

  Future<void> name(WidgetTester tester, String chat) async {
    await tester.enterText(_field, chat);
    await World.settle(tester);
  }

  // Harm: the task works alone, though the person named the chat it is to talk in.
  testWidgets('a start sends the chat that was typed, and none where none was', (tester) async {
    await open(tester);
    await toMore(tester);
    await name(tester, 'price-display');
    await World.toStartStep(tester, StartPage.review);
    expect(find.text('price-display'), findsOneWidget);
    await World.pressStart(tester);
    expect(World.backend.startedInChat, ['price-display']);
  });

  testWidgets('a start without a chat names none', (tester) async {
    await open(tester);
    await toMore(tester);
    await World.pressStart(tester);
    expect(World.backend.startedInChat, [null]);
  });

  // Harm: a name the machine refuses is found out only after the start, or a task joins a plan's talk.
  testWidgets('a name no chat can have holds the step with its reason', (tester) async {
    await open(tester);
    await toMore(tester);
    final next = find.byKey(const Key('wizard-next'));
    for (final refused in ['Price Display', '1st', 'p' * 49, 'plan-prices']) {
      await name(tester, refused);
      expect(tester.widget<TextField>(_field).decoration!.errorText, isNotNull, reason: refused);
      expect(tester.widget<ButtonStyleButton>(next).onPressed, isNull, reason: refused);
      expect(World.starting.ready, isFalse, reason: refused);
    }
    await name(tester, 'p' * 48);
    expect(tester.widget<TextField>(_field).decoration!.errorText, isNull);
    await World.pressStart(tester);
    expect(World.backend.startedInChat, ['p' * 48]);
  });

  // Harm: a chat of another project or a plan's is offered, and a task joins people it has nothing to do with.
  testWidgets("the project's chats are offered, stopped ones too, a plan's and another project's not", (tester) async {
    await open(
      tester,
      tasks: [
        World.aConversingTask('porelo-notes-search', 'notes', 'price-display'),
        World.aConversingTask('porelo-notes-import', 'notes', 'price-display'),
        World.aConversingTask('porelo-notes-print', 'notes', 'export-formats', running: false),
        World.aConversingTask('porelo-notes-planned', 'notes', 'plan-1'),
        World.aConversingTask('porelo-recipes-search', 'recipes', 'recipe-search'),
      ],
    );
    await toMore(tester);
    expect(_typed(tester), isEmpty);
    await tester.tap(_arrow);
    await World.settle(tester);
    expect(_offered(tester), ['export-formats', 'price-display']);
    await tester.tap(find.byKey(const ValueKey('start-chat price-display')));
    await World.settle(tester);
    expect(_typed(tester), 'price-display');
    await name(tester, 'another-one');
    await World.toStartStep(tester, StartPage.where);
    await World.chooseWhereItRuns(tester, project: 'recipes');
    await World.openMoreOptions(tester);
    expect(_typed(tester), isEmpty);
    await tester.tap(_arrow);
    await World.settle(tester);
    expect(_offered(tester), ['recipe-search']);
  });

  // Harm: the start goes to Default either way, and joins a chat named for another project.
  testWidgets('another project empties the field, whatever the repositories come from', (tester) async {
    await open(tester);
    await World.starting.chooseWay(StartWay.myForges);
    await World.settle(tester);
    World.starting
      ..talkIn('price-display')
      ..moveTo(const Project.named(defaultProject));
    await World.settle(tester);
    expect(World.starting.chat, isEmpty);
  });

  // Harm: a chat of the machine left before is kept, and a new one nobody asked for begins on the next.
  testWidgets('another machine empties the field and offers its own chats alone', (tester) async {
    await World.startBackend([World.aConversingTask('porelo-notes-search', 'notes', 'price-display')]);
    World.backend.theProjectsItHas = [_project('notes')];
    await World.startApp(tester);
    World.elsewhere.theProjectsItHas = [_project('notes')];
    World.elsewhere.publish(const []);
    await World.machines.add(const Machine(name: 'elsewhere', socketPath: '/unused'));
    World.machines.fleet.selectProject('notes');
    await iStartWorkInThisProject(tester);
    await toMore(tester);
    await tester.tap(_arrow);
    await World.settle(tester);
    await tester.tap(find.byKey(const ValueKey('start-chat price-display')));
    await World.settle(tester);
    await World.chooseAtTheStart(tester, 'start-machine', 'elsewhere');
    final held = World.elsewhere.tasksHeld = Completer<void>();
    await World.chooseAtTheStart(tester, 'start-project', 'notes');
    expect(World.starting.chat, isEmpty);
    expect(World.starting.chatsThere, isEmpty, reason: 'the next machine has not said its tasks yet');
    held.complete();
    await World.settle(tester);
    expect(World.starting.chatsThere, isEmpty);
    await toMore(tester);
    expect(_typed(tester), isEmpty);
    expect(_arrow, findsNothing);
  });

  // Harm: the machine cannot carry a chat, and what the person typed is lost or they are not told what to change.
  testWidgets('a refused chat is said on the page of the start, and Try again keeps its name', (tester) async {
    await open(tester);
    await toMore(tester);
    await name(tester, 'price-display');
    await World.pressStart(tester);
    World.backend.launch.addError(
      const OperationFailed(69, reason: 'conversations_unreachable', said: 'no installed transport keeps chats'),
    );
    await World.settle(tester);
    expect(find.textContaining('The task cannot take part in the chat you named.'), findsWidgets);
    // As another form opened meanwhile leaves it.
    World.starting.chat = '';
    await tester.tap(find.text('Try again'));
    await World.settle(tester);
    await World.openMoreOptions(tester);
    expect(_typed(tester), 'price-display');
  });

  // Harm: a person names a chat that the machine then leaves out without a word.
  testWidgets('in an offline project the field is locked with its reason', (tester) async {
    await open(tester, securityClass: 'offline');
    await toMore(tester);
    expect(tester.widget<TextField>(_field).enabled, isFalse);
    expect(find.text('This project is offline: its tasks take part in no chat.'), findsOneWidget);
  });
}
